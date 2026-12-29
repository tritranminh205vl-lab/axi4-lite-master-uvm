`define UVM_RUN
`timescale 1ns/1ps
interface bus_if(input logic ACLK);
 logic ARESETn=0,req_valid=0,req_write,req_ready,rsp_valid,rsp_err;
 logic [31:0] req_addr,req_wdata,rsp_rdata,AWADDR,WDATA,ARADDR,RDATA;
 logic [3:0] req_strb,WSTRB;
 logic [2:0] req_prot,AWPROT,ARPROT;
 logic [1:0] rsp_resp,BRESP,RRESP;
 logic AWVALID,WVALID,ARVALID,BREADY,RREADY;
 logic AWREADY,WREADY,ARREADY,BVALID,RVALID;
 integer da,dw,db,dr,dd,cut,checked=0,aborted=0;
 logic [1:0] code;
 bit [31:0] mem[0:4095];
 bit got_a,got_w,reading;
 logic [31:0] a,d;
 logic [3:0] s;
 integer ca,cw,cb,cr,cd;
 // Reactive slave. Delays count stalled edges, independently per channel.
 task automatic slave_tick;
   if(!ARESETn) begin
     AWREADY<=0; WREADY<=0; ARREADY<=0; BVALID<=0; RVALID<=0;
     got_a=0; got_w=0; reading=0;
     for(int i=0;i<4096;i++) mem[i]=0;
   end else begin
     if(req_valid && req_ready) begin
       ca=da; cw=dw; cb=db; cr=dr; cd=dd;
       AWREADY<=ca==0; WREADY<=cw==0; ARREADY<=cr==0;
     end
     if(AWVALID && AWREADY) begin
       if(got_a) $fatal(1,"duplicate AW");
       a=AWADDR; got_a=1; AWREADY<=0;
     end else if(AWVALID && !got_a) begin ca=ca-1; AWREADY<=ca==0; end
     if(WVALID && WREADY) begin
       if(got_w) $fatal(1,"duplicate W");
       d=WDATA; s=WSTRB; got_w=1; WREADY<=0;
     end else if(WVALID && !got_w) begin cw=cw-1; WREADY<=cw==0; end
     if(ARVALID && ARREADY) begin a=ARADDR; reading=1; ARREADY<=0; end
     if(got_a && got_w && !BVALID) begin
       if(cb==0) begin BVALID<=1; BRESP<=a>=16384 ? 3 : code; end
       else cb=cb-1;
     end
     else if(ARVALID) begin cr=cr-1; ARREADY<=cr==0; end
     if(reading && !RVALID) begin
       if(cd==0) begin
         RVALID<=1; RRESP<=a>=16384 ? 3 : code; RDATA<=mem[a[13:2]];
       end else cd=cd-1;
     end
     if(BVALID && BREADY) begin
       if(!BRESP) for(int j=0;j<4;j++)
         if(s[j]) mem[a[13:2]][8*j+:8]=d[8*j+:8];
       BVALID<=0; got_a=0; got_w=0;
     end
     if(RVALID && RREADY) begin RVALID<=0; reading=0; end
   end
 endtask

 task automatic issue(input integer i,input logic [31:0] x,y,z);
   @(negedge ACLK);
   ARESETn=1; req_valid=1;
   req_write=x[0]; req_addr={18'b0,x[12:1],2'b0};
   req_wdata=y; req_strb=x[16:13]; req_prot=x[19:17];
   da=z[5:0]%11; dw=z[11:6]%11; db=z[17:12]%11;
   dr=z[23:18]%11; dd=z[29:24]%11; cut=0;
   code=x[23:20]<13 ? 0 : (x[23:20]==15 ? 3 : 2);
   if(i<64) begin
     req_write=1; req_addr=4; req_strb=i%16; req_prot=i%8;
     da=0; dw=0; db=0; dr=0; dd=0; code=0;
     if(i<48) begin
       if(i<16) dw=4; else if(i<32) da=4;
     end else case(i)
       48,50,52: req_write=0;
       49: req_strb=15;
       51,53: begin code=2; req_write=i==51; end
       54,55: begin req_addr=16384; req_write=i==54; end
       56: begin da=20; dw=16; db=15; end
       57: begin req_write=0; dr=16; dd=18; end
       58: begin da=8; dw=8; cut=2; end
       59: begin da=8; cut=2; end
       60: begin db=8; cut=3; end
       61: begin req_write=0; dd=8; cut=3; end
       62: req_addr=0;
       63: req_addr=16380;
     endcase
   end
   if(!req_write) req_strb=0;
   do @(posedge ACLK); while(!req_ready);
   @(negedge ACLK); req_valid=0;
   if(cut!=0) begin
     repeat(cut) @(negedge ACLK);
     ARESETn=0; repeat(2) @(negedge ACLK); ARESETn=1;
   end else begin
     while(!rsp_valid) @(negedge ACLK);
     @(posedge ACLK);
   end
 endtask
endinterface


`ifndef BUG_ID
`define BUG_ID 0
`endif
`ifdef UVM_RUN
package bench;
 import uvm_pkg::*;
 `include "uvm_macros.svh"
 class item extends uvm_sequence_item;
   `uvm_object_utils(item)
   rand bit [31:0] x,y,z;
   int idx;
   constraint traffic { x[0] dist {0:=1,1:=1}; }
   function new(string name="item"); super.new(name); endfunction
 endclass

 class traffic_seq extends uvm_sequence #(item);
   `uvm_object_utils(traffic_seq)
   function new(string name="traffic_seq"); super.new(name); endfunction
   task body();
     for(int i=0;i<10064;i++) begin
       item t=item::type_id::create("t");
       start_item(t);
       if(!t.randomize()) `uvm_fatal("RND","randomization failed")
       t.idx=i;
       finish_item(t);
     end
   endtask
 endclass

 class upstream_driver extends uvm_driver #(item);
   `uvm_component_utils(upstream_driver)
   virtual bus_if v;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   task run_phase(uvm_phase phase);
     forever begin
       seq_item_port.get_next_item(req);
       v.issue(req.idx,req.x,req.y,req.z);
       seq_item_port.item_done();
     end
   endtask
 endclass

 class upstream_agent extends uvm_agent;
   `uvm_component_utils(upstream_agent)
   uvm_sequencer #(item) sq;
   upstream_driver drv;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     sq=new("sq",this);
     drv=upstream_driver::type_id::create("drv",this);
     if(!uvm_config_db#(virtual bus_if)::get(this,"","v",drv.v))
       `uvm_fatal("VIF","missing upstream interface")
   endfunction
   function void connect_phase(uvm_phase phase);
     drv.seq_item_port.connect(sq.seq_item_export);
   endfunction
 endclass

 class slave_agent extends uvm_agent;
   `uvm_component_utils(slave_agent)
   virtual bus_if v;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   task run_phase(uvm_phase phase);
     if(!uvm_config_db#(virtual bus_if)::get(this,"","v",v))
       `uvm_fatal("VIF","missing slave interface")
     forever begin @(posedge v.ACLK); v.slave_tick(); end
   endtask
 endclass

 class axi_env extends uvm_env;
   `uvm_component_utils(axi_env)
   upstream_agent up;
   slave_agent slave;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     up=upstream_agent::type_id::create("up",this);
     slave=slave_agent::type_id::create("slave",this);
   endfunction
 endclass

 class regression extends uvm_test;
   `uvm_component_utils(regression)
   axi_env env;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     env=axi_env::type_id::create("env",this);
   endfunction
   task run_phase(uvm_phase phase);
     traffic_seq seq=new();
     virtual bus_if v;
     phase.raise_objection(this);
     v=env.up.drv.v;
     repeat(3) @(posedge v.ACLK);
     seq.start(env.up.sq);
     repeat(3) @(negedge v.ACLK);
     if(v.checked!=10060 || v.aborted!=4)
       `uvm_fatal("COUNT","incomplete regression")
     `uvm_info("RESULT",$sformatf("checked=%0d reset_aborts=%0d",v.checked,v.aborted),UVM_NONE)
     phase.drop_objection(this);
   endtask
 endclass
endpackage

`endif
module tb_top;
 bit ACLK;
 always #5 ACLK=~ACLK;
 bus_if v(ACLK);
 axi4lite_master #(.BUG(`BUG_ID)) dut(
   .ACLK(v.ACLK),
   .ARESETn(v.ARESETn),
   .req_valid(v.req_valid),
   .req_write(v.req_write),
   .req_addr(v.req_addr),
   .req_wdata(v.req_wdata),
   .req_strb(v.req_strb),
   .req_prot(v.req_prot),
   .req_ready(v.req_ready),
   .rsp_valid(v.rsp_valid),
   .rsp_err(v.rsp_err),
   .rsp_rdata(v.rsp_rdata),
   .rsp_resp(v.rsp_resp),
   .AWVALID(v.AWVALID),
   .WVALID(v.WVALID),
   .ARVALID(v.ARVALID),
   .BREADY(v.BREADY),
   .RREADY(v.RREADY),
   .AWADDR(v.AWADDR),
   .WDATA(v.WDATA),
   .ARADDR(v.ARADDR),
   .AWPROT(v.AWPROT),
   .ARPROT(v.ARPROT),
   .WSTRB(v.WSTRB),
   .AWREADY(v.AWREADY),
   .WREADY(v.WREADY),
   .ARREADY(v.ARREADY),
   .BVALID(v.BVALID),
   .RVALID(v.RVALID),
   .BRESP(v.BRESP),
   .RRESP(v.RRESP),
   .RDATA(v.RDATA));
 // Independent sampled-pin checker shared by UVM and Icarus.
bit [31:0] model[0:4095];
logic [31:0] ea,ed,rd;
logic [3:0] es;
logic [2:0] ep;
logic [1:0] ec;
bit busy,wr,ha,hw,hr,done;
integer age,ta,tw,tr;
always @(posedge ACLK) begin
 if(!v.ARESETn) begin
   if(busy) v.aborted++;
   busy=0; done=0;
   if($time>5 && {v.AWVALID,v.WVALID,v.ARVALID}!==0) $fatal(1,"reset valid");
   for(int j=0;j<4096;j++) model[j]=0;
 end else begin
   if(v.rsp_valid!==done) $fatal(1,"response timing");
   if(done) begin
     if({v.rsp_resp,v.rsp_err}!=={ec,ec[1]} || (!wr && v.rsp_rdata!==rd))
       $fatal(1,"upstream response");
     v.checked++; busy=0; done=0;
   end
   if(busy) begin
     age++;
     if(age>100) $fatal(1,"timeout");
     if({v.AWVALID,v.WVALID,v.ARVALID}!=={wr&&!ha,wr&&!hw,!wr&&!hr})
       $fatal(1,"missing or repeated VALID");
     if(v.AWVALID && {v.AWADDR,v.AWPROT}!=={ea,ep}) $fatal(1,"AW payload");
     if(v.WVALID && {v.WDATA,v.WSTRB}!=={ed,es}) $fatal(1,"W payload");
     if(v.ARVALID && {v.ARADDR,v.ARPROT}!=={ea,ep}) $fatal(1,"AR payload");
     if(v.BVALID || v.RVALID) begin
       if(wr ? !(ha&&hw&&v.BVALID&&v.BREADY) : !(hr&&v.RVALID&&v.RREADY))
         $fatal(1,"response order");
       if((wr?v.BRESP:v.RRESP)!==ec) $fatal(1,"response code");
       rd=v.RDATA;
       if(!ec && wr) for(int b=0;b<4;b++)
         if(es[b]) model[ea[13:2]][8*b+:8]=ed[8*b+:8];
       if(!ec && !wr && rd!==model[ea[13:2]]) $fatal(1,"readback");
       done=1;
     end
     if(v.AWVALID&&v.AWREADY) begin ha=1; ta=age; end
     if(v.WVALID&&v.WREADY) begin hw=1; tw=age; end
     if(v.ARVALID&&v.ARREADY) begin hr=1; tr=age; end
   end else if(v.AWVALID||v.WVALID||v.ARVALID||v.BVALID||v.RVALID)
     $fatal(1,"orphan transfer");
   if(v.req_valid&&v.req_ready) begin
     if(busy) $fatal(1,"overlap");
     busy=1; age=0; ha=0; hw=0; hr=0;
     wr=v.req_write; ea=v.req_addr; ed=v.req_wdata; es=v.req_strb; ep=v.req_prot;
     ec=ea>=16384 ? 3 : v.code;
   end
 end
end
initial begin #50000000; $fatal(1,"global timeout"); end



`ifdef UVM_RUN
 import uvm_pkg::*;
 import bench::*;
 a_AW_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.AWVALID && !v.AWREADY |=> v.AWVALID);
a_AW_stable: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.AWVALID && !v.AWREADY |=> $stable({v.AWADDR,v.AWPROT}));
a_W_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.WVALID && !v.WREADY |=> v.WVALID);
a_W_stable: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.WVALID && !v.WREADY |=> $stable({v.WDATA,v.WSTRB}));
a_AR_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.ARVALID && !v.ARREADY |=> v.ARVALID);
a_AR_stable: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.ARVALID && !v.ARREADY |=> $stable({v.ARADDR,v.ARPROT}));
a_B_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.BVALID && !v.BREADY |=> v.BVALID);
a_B_stable: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.BVALID && !v.BREADY |=> $stable({v.BRESP}));
a_R_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.RVALID && !v.RREADY |=> v.RVALID);
a_R_stable: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.RVALID && !v.RREADY |=> $stable({v.RDATA,v.RRESP}));
a_reset: assert property (@(posedge ACLK) !v.ARESETn |=> !(v.AWVALID||v.WVALID||v.ARVALID));
a_known: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 !$isunknown({v.AWVALID,v.WVALID,v.BREADY,v.ARVALID,v.RREADY,v.AWREADY,v.WREADY,v.BVALID,v.ARREADY,v.RVALID}));
a_b: assert property (@(posedge ACLK) disable iff(!v.ARESETn) v.BVALID |-> ha && hw);
a_r: assert property (@(posedge ACLK) disable iff(!v.ARESETn) v.RVALID |-> hr);
covergroup transactions;
 op: coverpoint wr;
 resp: coverpoint ec { bins ok={0}; bins slave={2}; bins decode={3}; }
 prot: coverpoint ep;
 mask: coverpoint es iff(wr) {bins masks[]={[0:15]};}
 ordering: coverpoint (ta<tw ? 0 : ta==tw ? 1 : 2) iff(wr) {bins orders[]={[0:2]};}
 region: coverpoint ea {bins low={[0:4095]}; bins mid={[4096:12287]}; bins high={[12288:16383]}; bins invalid=default;}
 cross op,resp;
 cross op,prot;
 cross ordering,resp;
 cross mask,ordering;
 delay0: coverpoint (ta-1) iff(wr) {bins zero={0}; bins short_d={[1:3]}; bins mid_d={[4:10]}; bins long_d={[11:100]};}
 delay1: coverpoint (tw-1) iff(wr) {bins zero={0}; bins short_d={[1:3]}; bins mid_d={[4:10]}; bins long_d={[11:100]};}
 delay2: coverpoint (age-1-(ta>tw?ta:tw)) iff(wr) {bins zero={0}; bins short_d={[1:3]}; bins mid_d={[4:10]}; bins long_d={[11:100]};}
 delay3: coverpoint (tr-1) iff(!wr) {bins zero={0}; bins short_d={[1:3]}; bins mid_d={[4:10]}; bins long_d={[11:100]};}
 delay4: coverpoint (age-1-tr) iff(!wr) {bins zero={0}; bins short_d={[1:3]}; bins mid_d={[4:10]}; bins long_d={[11:100]};}
endgroup
transactions cg=new();
always @(negedge ACLK) if(done) cg.sample();
final $display("AXI functional coverage %0.2f%%",cg.get_inst_coverage());

 initial begin
   uvm_config_db#(virtual bus_if)::set(null,"*","v",v);
   run_test("regression");
 end
`else
 integer seed,n;
 logic [31:0] x,y,z;
 always @(posedge ACLK) v.slave_tick();
 initial begin
   if(!$value$plusargs("seed=%d",seed)) seed=1;
   if(!$value$plusargs("n=%d",n)) n=504;
   repeat(3) @(posedge ACLK);
   for(int i=0;i<n;i++) begin
     x=$random(seed); y=$random(seed); z=$random(seed);
     v.issue(i,x,y,z);
   end
   repeat(3) @(negedge ACLK);
   if(busy || v.checked!=n-4 || v.aborted!=4) $fatal(1,"pending");
   $display("PASS checked=%0d aborted=%0d",v.checked,v.aborted);
   $finish;
 end
`endif
endmodule
