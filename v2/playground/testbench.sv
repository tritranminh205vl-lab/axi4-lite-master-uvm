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
 integer checked=0,aborted=0;
 logic rsp_ready=0;
 integer mode=0,issued=0,cycles=0;
 bit passed=0,finished=0;
 // 16 entries exceed the DUT credit limit. The responder sees only AXI.
 logic [31:0] ram[0:4095],sa[0:15],sd[0:15],sr[0:15];
 logic [3:0] sm[0:15];
 logic [1:0] sb[0:15],se[0:15];
 integer na,nw,np,nb,nr,no;
 function automatic logic [1:0] decode(input logic [31:0] a);
   decode=a>=16384 ? 3 : a>=12288 ? 2 : 0;
 endfunction
 task automatic slave(input logic [31:0] policy);
   if(!ARESETn) begin
     na=0; nw=0; np=0; nb=0; nr=0; no=0;
     AWREADY<=0; WREADY<=0; ARREADY<=0; BVALID<=0; RVALID<=0;
     for(int j=0;j<4096;j++) ram[j]=0;
   end else begin
     AWREADY<=mode==0 ? policy[0] : mode!=2 && mode!=5;
     WREADY<=mode==0 ? policy[1] : mode!=1 && mode!=5;
     ARREADY<=mode==0 ? policy[2] : mode!=5;
     if(AWVALID && AWREADY) begin sa[na%16]=AWADDR; na++; end
     if(WVALID && WREADY) begin sd[nw%16]=WDATA; sm[nw%16]=WSTRB; nw++; end
     if(np<na && np<nw) begin
       sb[np%16]=decode(sa[np%16]);
       if(sb[np%16]==0) for(int j=0;j<4;j++)
         if(sm[np%16][j]) ram[sa[np%16][13:2]][8*j+:8]=sd[np%16][8*j+:8];
       np++;
     end
     if(ARVALID && ARREADY) begin
       se[nr%16]=decode(ARADDR); sr[nr%16]=ram[ARADDR[13:2]]; nr++;
     end
     if(BVALID && BREADY) begin nb++; BVALID<=0; end
     else if(!BVALID && nb<np && (mode==4 || (mode==0 && policy[3]))) begin
       BVALID<=1; BRESP<=sb[nb%16];
     end
     if(RVALID && RREADY) begin no++; RVALID<=0; end
     else if(!RVALID && no<nr && (mode==4 || mode==6 || (mode==0 && policy[4]))) begin
       RVALID<=1; RDATA<=sr[no%16]; RRESP<=se[no%16];
     end
   end
 endtask

 bit accepted;
 always @(posedge ACLK) accepted<=req_valid && req_ready;
 task automatic drive(input logic [31:0] x,y);
   cycles++;
   // Three full windows cancelled at different phases, then reorder and drain.
   case(cycles)
     4: begin ARESETn=1; mode=1; end
     15,34,53: begin ARESETn=0; req_valid=0; end
     18: begin ARESETn=1; mode=2; end
     37: begin ARESETn=1; mode=3; end
     56: begin ARESETn=1; mode=5; end
     76: mode=6;
     92: mode=4;
     114: mode=0;
   endcase
   rsp_ready=cycles>=101 && (mode!=0 || x[31]);
   if(accepted) begin issued++; req_valid=0; end
   if(ARESETn && !req_valid && issued<10076) begin
     req_valid=1;
     req_write=issued<16 ? !(issued%2) : x[0];
     req_addr=issued<16 ? issued*4 : (x[14:1]%4608)*4;
     req_wdata=y; req_strb=x[18:15]; req_prot=x[21:19];
   end
   if(checked+aborted==10076) finished=1;
 endtask
endinterface

`ifdef UVM_RUN
package bench;
 import uvm_pkg::*;
 `include "uvm_macros.svh"
 class cycle_item extends uvm_sequence_item;
   `uvm_object_utils(cycle_item)
   rand bit [31:0] control_word,data;
   constraint balanced { control_word[0] dist {0:=1,1:=1}; }
   function new(string name="cycle_item"); super.new(name); endfunction
 endclass
 class stream extends uvm_sequence #(cycle_item);
   `uvm_object_utils(stream)
   virtual bus_if v;
   function new(string name="stream"); super.new(name); endfunction
   task body();
     while(!v.passed) begin
       cycle_item t=cycle_item::type_id::create("t");
       start_item(t);
       if(!t.randomize()) `uvm_fatal("RAND","cycle randomization failed")
       finish_item(t);
     end
   endtask
 endclass
 class cycle_driver extends uvm_driver #(cycle_item);
   `uvm_component_utils(cycle_driver)
   virtual bus_if v;
   bit responder;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   task run_phase(uvm_phase phase);
     forever begin
       seq_item_port.get_next_item(req);
       if(responder) begin
         @(posedge v.ACLK);
         v.slave(req.control_word);
       end else begin
         @(negedge v.ACLK);
         v.drive(req.control_word,req.data);
       end
       seq_item_port.item_done();
     end
   endtask
 endclass
 class channel_agent extends uvm_agent;
   `uvm_component_utils(channel_agent)
   uvm_sequencer #(cycle_item) sq;
   cycle_driver drv;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     sq=new("sq",this);
     drv=cycle_driver::type_id::create("drv",this);
     if(!uvm_config_db#(virtual bus_if)::get(this,"","v",drv.v))
       `uvm_fatal("VIF","missing interface")
   endfunction
   function void connect_phase(uvm_phase phase);
     drv.seq_item_port.connect(sq.seq_item_export);
   endfunction
   task start_stream();
     stream seq=new();
     seq.v=drv.v;
     seq.start(sq);
   endtask
 endclass
 class axi_env extends uvm_env;
   `uvm_component_utils(axi_env)
   channel_agent up,slave;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     up=channel_agent::type_id::create("up",this);
     slave=channel_agent::type_id::create("slave",this);
   endfunction
   function void connect_phase(uvm_phase phase);
     slave.drv.responder=1;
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
     phase.raise_objection(this);
     fork
       env.up.start_stream();
       env.slave.start_stream();
     join
     phase.drop_objection(this);
   endtask
 endclass
endpackage

`endif
module tb_top;
 bit ACLK;
 always #5 ACLK=~ACLK;
 bus_if v(ACLK);
 axi4lite_master_v2 dut(.rsp_ready(v.rsp_ready),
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
 // Independent FIFO of request indices for each AXI direction.
integer reads[0:15],writes[0:15],at,wt,bt,rt,dt,nt,mt,front=0,back=0,pair_n;
logic [31:0] model[0:4095],a[0:15],d[0:15],expected[0:15];
logic [3:0] s[0:15];
logic [2:0] p[0:15];
logic [1:0] e[0:15];
bit ready[0:15];
integer full=0,overlap=0,both=0,stall=0,reorder=0,refill=0,dual=0;
integer waits=0,q,h;
bit stuck;
logic [34:0] held;
always @(posedge ACLK) begin
 if(!v.ARESETn) begin
   v.aborted+=back-front;
   front=0; back=0; at=0; wt=0; bt=0; rt=0; dt=0; nt=0; mt=0; pair_n=0;
   stuck=0; waits=0;
   for(int i=0;i<4096;i++) model[i]=0;
 end else begin
   h=front%16;
   if(v.rsp_valid!==(front<back && ready[h])) $fatal(1,"retirement order");
   if(stuck && held!=={v.rsp_err,v.rsp_resp,v.rsp_rdata}) $fatal(1,"unstable response");
   stuck=v.rsp_valid && !v.rsp_ready;
   held={v.rsp_err,v.rsp_resp,v.rsp_rdata};
   if(stuck) stall++;
   if(back-front==4) full++;
   if(v.req_ready!==((back-front<4)||(v.rsp_valid&&v.rsp_ready))) $fatal(1,"credit");
   if(v.rsp_valid && v.rsp_ready) begin
     if(held!=={e[h][1],e[h],expected[h]}) $fatal(1,"response mismatch");
     if(back-front==4 && v.req_valid) refill++;
     front++; v.checked++; waits=0;
   end else if(front<back) begin waits++; if(waits>500) $fatal(1,"no progress"); end
   if({v.AWVALID,v.WVALID,v.ARVALID}!=={at<nt,wt<nt,rt<mt}) $fatal(1,"issue order");
   if(v.AWVALID) begin
     q=writes[at%16];
     if({v.AWADDR,v.AWPROT}!=={a[q],p[q]}) $fatal(1,"AW");
     if(v.AWREADY) at++;
   end
   if(v.WVALID) begin
     q=writes[wt%16];
     if({v.WDATA,v.WSTRB}!=={d[q],s[q]}) $fatal(1,"W");
     if(v.WREADY) wt++;
   end
   if(pair_n<at && pair_n<wt) begin
     q=writes[pair_n%16];
     if(!e[q]) for(int j=0;j<4;j++) if(s[q][j]) model[a[q][13:2]][j*8+:8]=d[q][j*8+:8];
     pair_n++;
   end
   if(v.ARVALID) begin
     q=reads[rt%16];
     if({v.ARADDR,v.ARPROT}!=={a[q],p[q]}) $fatal(1,"AR");
     if(v.ARREADY) begin expected[q]=model[a[q][13:2]]; rt++; end
   end
   if(pair_n>bt && rt>dt) overlap++;
   if(pair_n-bt>=2 && rt-dt>=2) dual++;
   if(v.BVALID && v.RVALID) both++;
   if(v.BVALID) begin
     q=writes[bt%16];
     if(bt>=pair_n || !v.BREADY || v.BRESP!==e[q]) $fatal(1,"B");
     ready[q]=1; bt++;
   end
   if(v.RVALID) begin
     q=reads[dt%16];
     if(dt>=rt || !v.RREADY || {v.RRESP,v.RDATA}!=={e[q],expected[q]}) $fatal(1,"R");
     if(q!=h && !ready[h]) reorder++;
     ready[q]=1; dt++;
   end
   if(v.req_valid && v.req_ready) begin
     q=back%16; back++; ready[q]=0;
     a[q]=v.req_addr; d[q]=v.req_wdata; s[q]=v.req_strb; p[q]=v.req_prot;
     e[q]=a[q]>=16384 ? 3 : a[q]>=12288 ? 2 : 0;
     expected[q]=0;
     if(v.req_write) begin writes[nt%16]=q; nt++; end
     else begin reads[mt%16]=q; mt++; end
   end
 end
end
initial begin
 wait(v.finished);
 @(negedge ACLK);
 $display("V2 checked=%0d aborted=%0d full=%0d overlap=%0d two_each=%0d B_and_R=%0d stalled=%0d reordered=%0d refill=%0d",
 v.checked,v.aborted,full,overlap,dual,both,stall,reorder,refill);
 if(v.checked!=10064 || v.aborted!=12 || front!=back || nt!=bt || mt!=dt ||
    !full || !overlap || !dual || !both || !stall || !reorder || !refill) $fatal(1,"coverage or drain");
 v.passed=1;
end
initial begin #5000000; $fatal(1,"timeout"); end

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
a_hold: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.rsp_valid && !v.rsp_ready |=> v.rsp_valid && $stable({v.rsp_resp,v.rsp_err,v.rsp_rdata}));
a_req: assert property (@(posedge ACLK) disable iff(!v.ARESETn)
 v.req_valid && !v.req_ready |=> v.req_valid && $stable({v.req_addr,v.req_write,v.req_strb,v.req_wdata,v.req_prot}));
a_limit: assert property (@(posedge ACLK) disable iff(!v.ARESETn) dut.count<=4);
covergroup concurrency @(posedge ACLK);
 depth: coverpoint dut.count iff(v.ARESETn) {bins occupancy[]={[0:4]};}
 op: coverpoint v.req_write iff(v.req_valid && v.req_ready);
 mask: coverpoint v.req_strb iff(v.req_valid && v.req_ready && v.req_write) {bins masks[]={[0:15]};}
 prot: coverpoint v.req_prot iff(v.req_valid && v.req_ready);
 cross op,prot;
 channels: coverpoint {v.BVALID,v.RVALID} iff(v.ARESETn);
 feedback: coverpoint {v.rsp_valid,v.rsp_ready} iff(v.ARESETn);
 status: coverpoint v.rsp_resp iff(v.rsp_valid && v.rsp_ready) {bins ok={0}; bins slave={2}; bins decode={3};}
 reset_phase: coverpoint v.cycles iff(!v.ARESETn) {bins idle={1}; bins aw={15}; bins w={34}; bins waiting={53};}
endgroup
concurrency cg=new();
final $display("V2 functional coverage %0.2f%%",cg.get_inst_coverage());

 initial begin
   uvm_config_db#(virtual bus_if)::set(null,"*","v",v);
   run_test("regression");
 end
`else
 integer seed,other;
 initial begin
   if(!$value$plusargs("seed=%d",seed)) seed=1;
   other=seed+1000;
   wait(v.passed); $finish;
 end
 always @(posedge ACLK) v.slave($random(other));
 always @(negedge ACLK) v.drive($random(seed),$random(seed));
`endif
endmodule
