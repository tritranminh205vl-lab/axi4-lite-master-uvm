`timescale 1ns/1ps
`include "bus.sv"
`ifndef BUG_ID
`define BUG_ID 0
`endif
`ifdef UVM_RUN
`include "agents.sv"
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
 `include "check.svh"
`ifdef UVM_RUN
 import uvm_pkg::*;
 import bench::*;
 `include "protocol.svh"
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
