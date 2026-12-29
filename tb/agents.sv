package bench;
 import uvm_pkg::*;
 `include "uvm_macros.svh"
 class item extends uvm_sequence_item;
   `uvm_object_utils(item)
   rand bit [31:0] x,y,z;
   int idx;
   constraint traffic { x[0] dist {0:=1,1:=1}; }
   function new(string name="item"); super.new(name); endfunction
 endclass

 class traffic_seq extends uvm_sequence #(item);
   `uvm_object_utils(traffic_seq)
   function new(string name="traffic_seq"); super.new(name); endfunction
   task body();
     for(int i=0;i<10064;i++) begin
       item t=item::type_id::create("t");
       start_item(t);
       if(!t.randomize()) `uvm_fatal("RND","randomization failed")
       t.idx=i;
       finish_item(t);
     end
   endtask
 endclass

 class upstream_driver extends uvm_driver #(item);
   `uvm_component_utils(upstream_driver)
   virtual bus_if v;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   task run_phase(uvm_phase phase);
     forever begin
       seq_item_port.get_next_item(req);
       v.issue(req.idx,req.x,req.y,req.z);
       seq_item_port.item_done();
     end
   endtask
 endclass

 class upstream_agent extends uvm_agent;
   `uvm_component_utils(upstream_agent)
   uvm_sequencer #(item) sq;
   upstream_driver drv;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     sq=new("sq",this);
     drv=upstream_driver::type_id::create("drv",this);
     if(!uvm_config_db#(virtual bus_if)::get(this,"","v",drv.v))
       `uvm_fatal("VIF","missing upstream interface")
   endfunction
   function void connect_phase(uvm_phase phase);
     drv.seq_item_port.connect(sq.seq_item_export);
   endfunction
 endclass

 class slave_agent extends uvm_agent;
   `uvm_component_utils(slave_agent)
   virtual bus_if v;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   task run_phase(uvm_phase phase);
     if(!uvm_config_db#(virtual bus_if)::get(this,"","v",v))
       `uvm_fatal("VIF","missing slave interface")
     forever begin @(posedge v.ACLK); v.slave_tick(); end
   endtask
 endclass

 class axi_env extends uvm_env;
   `uvm_component_utils(axi_env)
   upstream_agent up;
   slave_agent slave;
   function new(string name,uvm_component parent); super.new(name,parent); endfunction
   function void build_phase(uvm_phase phase);
     super.build_phase(phase);
     up=upstream_agent::type_id::create("up",this);
     slave=slave_agent::type_id::create("slave",this);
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
     traffic_seq seq=new();
     virtual bus_if v;
     phase.raise_objection(this);
     v=env.up.drv.v;
     repeat(3) @(posedge v.ACLK);
     seq.start(env.up.sq);
     repeat(3) @(negedge v.ACLK);
     if(v.checked!=10060 || v.aborted!=4)
       `uvm_fatal("COUNT","incomplete regression")
     `uvm_info("RESULT",$sformatf("checked=%0d reset_aborts=%0d",v.checked,v.aborted),UVM_NONE)
     phase.drop_objection(this);
   endtask
 endclass
endpackage
