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
