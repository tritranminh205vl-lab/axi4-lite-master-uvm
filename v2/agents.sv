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
