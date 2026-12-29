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
