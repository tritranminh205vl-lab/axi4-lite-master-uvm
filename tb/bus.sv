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

