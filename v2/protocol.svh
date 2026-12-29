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
