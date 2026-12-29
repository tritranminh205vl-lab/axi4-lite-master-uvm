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


