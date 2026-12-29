`timescale 1ns/1ps
module axi4lite_master_v2(
 input logic ACLK,ARESETn,req_valid,req_write,rsp_ready,
 input logic [31:0] req_addr,req_wdata,
 input logic [3:0] req_strb,
 input logic [2:0] req_prot,
 output logic req_ready,rsp_valid,rsp_err,
 output logic [31:0] rsp_rdata,
 output logic [1:0] rsp_resp,
 output logic AWVALID,WVALID,ARVALID,BREADY,RREADY,
 output logic [31:0] AWADDR,WDATA,ARADDR,
 output logic [2:0] AWPROT,ARPROT,
 output logic [3:0] WSTRB,
 input logic AWREADY,WREADY,ARREADY,BVALID,RVALID,
 input logic [1:0] BRESP,RRESP,
 input logic [31:0] RDATA);

 // Four entries in upstream issue order. Each channel independently
 // selects its oldest eligible slot. Reverse scan gives oldest priority.
 logic [1:0] head,tail,aw,w,ar,b,r;
 logic [2:0] count;
 logic [3:0] live,write,addr_sent,data_sent,complete_q;
 logic [31:0] addr[0:3],payload[0:3],result[0:3];
 logic [2:0] prot[0:3];
 logic [3:0] mask[0:3];
 logic [1:0] status[0:3];
 integer k;
 always_comb begin
   aw=0; w=0; ar=0; b=0; r=0;
   AWVALID=0; WVALID=0; ARVALID=0; BREADY=0; RREADY=0;
   for(int i=3;i>=0;i--) begin
     k=(head+i)&3;
     if(live[k] && !complete_q[k]) begin
       if(write[k]) begin
         if(!addr_sent[k]) begin aw=k[1:0]; AWVALID=1; end
         if(!data_sent[k]) begin w=k[1:0]; WVALID=1; end
         if(addr_sent[k] && data_sent[k]) begin b=k[1:0]; BREADY=1; end
       end else if(!addr_sent[k]) begin ar=k[1:0]; ARVALID=1; end
       else begin r=k[1:0]; RREADY=1; end
     end
   end
 end
 assign AWADDR=addr[aw];
 assign AWPROT=prot[aw];
 assign WDATA=payload[w];
 assign WSTRB=mask[w];
 assign ARADDR=addr[ar];
 assign ARPROT=prot[ar];
 assign rsp_valid=live[head] && complete_q[head];
 assign rsp_resp=status[head];
 assign rsp_err=rsp_resp[1];
 assign rsp_rdata=result[head];
 wire pop=rsp_valid && rsp_ready;
 assign req_ready=ARESETn && (count<4 || pop);
 wire push=req_valid && req_ready;
 always_ff @(posedge ACLK or negedge ARESETn)
   if(!ARESETn) begin
     head<=0; tail<=0; count<=0; live<=0; complete_q<=0;
     addr_sent<=0; data_sent<=0; write<=0;
   end else begin
     count<=count+push-pop;
     if(AWVALID && AWREADY) addr_sent[aw]<=1;
     if(WVALID && WREADY) data_sent[w]<=1;
     if(ARVALID && ARREADY) addr_sent[ar]<=1;
     if(BVALID && BREADY) begin
       complete_q[b]<=1; status[b]<=BRESP; result[b]<=0;
     end
     if(RVALID && RREADY) begin
       complete_q[r]<=1; status[r]<=RRESP; result[r]<=RDATA;
     end
     if(pop) begin live[head]<=0; head<=head+1'b1; end
     // Allocation wins when a full queue retires and refills the same slot.
     if(push) begin
       live[tail]<=1; complete_q[tail]<=0;
       addr_sent[tail]<=0; data_sent[tail]<=0;
       write[tail]<=req_write; addr[tail]<=req_addr; prot[tail]<=req_prot;
       payload[tail]<=req_wdata; mask[tail]<=req_strb;
       tail<=tail+1'b1;
     end
   end
endmodule
