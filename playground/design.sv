`timescale 1ns/1ps
module axi4lite_master #(parameter BUG=0)(
 input logic ACLK,ARESETn,req_valid,req_write,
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
 typedef enum logic [2:0] {IDLE,SEND,ACK,ADDR,DATA} state_t;
 state_t state;
 logic aw_done,w_done,repeat_rsp;
 logic [31:0] addr_q,data_q;
 logic [2:0] prot_q;
 logic [3:0] strb_q;
 assign req_ready=ARESETn && state==IDLE;
 assign AWVALID=(state==SEND && !aw_done) || (BUG==9 && !ARESETn);
 assign WVALID=state==SEND && (!w_done || BUG==6);
 assign ARVALID=state==ADDR;
 assign BREADY=state==ACK;
 assign RREADY=state==DATA;
 assign AWADDR=addr_q ^ (BUG==4 ? 4 : 0);
 assign ARADDR=addr_q;
 assign AWPROT=prot_q;
 assign ARPROT=prot_q;
 assign WDATA=data_q;
 assign WSTRB=BUG==3 ? 4'hf : strb_q;
 assign rsp_err=rsp_resp[1] && BUG!=7;
 always_ff @(posedge ACLK or negedge ARESETn)
   if(!ARESETn) begin
     state<=IDLE; rsp_valid<=0; repeat_rsp<=0;
     aw_done<=0; w_done<=0; rsp_resp<=0; rsp_rdata<=0;
     addr_q<=0; data_q<=0; prot_q<=0; strb_q<=0;
   end else begin
     rsp_valid<=repeat_rsp; repeat_rsp<=0;
     case(state)
       IDLE: if(req_valid) begin
         addr_q<=req_addr; data_q<=req_wdata;
         prot_q<=req_prot; strb_q<=req_strb;
         aw_done<=0; w_done<=0;
         state<=req_write ? SEND : ADDR;
       end
       SEND: begin
         if(AWREADY || BUG==1) aw_done<=1;
         if(WREADY) w_done<=1;
         if(BUG==2 && !WREADY) data_q<=~data_q;
         if(BUG==5 ? AWREADY && WREADY :
            (aw_done || AWREADY) && (w_done || WREADY)) state<=ACK;
       end
       ACK: if(BVALID) begin
         rsp_resp<=BRESP; rsp_valid<=1; state<=IDLE;
         repeat_rsp<=BUG==10;
       end
       ADDR: if(ARREADY) state<=DATA;
       DATA: if(RVALID) begin
         rsp_rdata<=RDATA ^ (BUG==8 ? 1 : 0);
         rsp_resp<=RRESP; rsp_valid<=1; state<=IDLE;
       end
       default: state<=IDLE;
     endcase
   end
endmodule
