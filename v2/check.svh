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
