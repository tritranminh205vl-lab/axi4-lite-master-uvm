# AXI4-Lite Master Verification

## [Version 2 · Four outstanding requests](v2/README.md)

**[Run Version 2 on EDA Playground](https://www.edaplayground.com/x/Th6R)** with Siemens Questa 2025.2 and UVM 1.2.

The pipelined master runs reads and writes concurrently, buffers responses
and supports upstream backpressure with in-order retirement. The UVM slave
has its own sequencer. Run `make test-v2` for the 20-seed regression and
ten mutation checks, or use the [EDA Playground files](v2/playground).

[Questa V2 results](evidence/questa-v2.log) · [Icarus V2 results](evidence/v2.log) · [GitHub Actions](https://github.com/tritranminh205vl-lab/axi4-lite-master-uvm/actions/workflows/regression.yml)

## Version 1 · Single outstanding request

**[Run Version 1 on EDA Playground](https://www.edaplayground.com/x/HVNX)** with Siemens Questa 2025.2 and UVM 1.2.

A 32-bit single-outstanding AXI4-Lite master with a UVM 1.2 testbench.
This project carries the upstream request/response contract, byte prediction
and two-level regression approach from [my APB4 project](https://github.com/tritranminh205vl-lab/apb4-rtl-dv/tree/b35cbf1)
into a five-channel design. A reactive slave replaces the APB peripherals.

```text
traffic_seq -> upstream_agent -> req/rsp -> master -> AW,W,AR -> slave_agent
                                              ^------ B,R ---------|
                   sampled upstream and AXI pins
                                |
               scoreboard + reference RAM + SVA + coverage
```

## Measured results

| Run | Result | Evidence |
|---|---|---|
| EDA Playground, Questa 2025.2, UVM 1.2 | 10,060 completions, 4 reset cancellations, 0 UVM warnings/errors/fatals | [console excerpt](evidence/questa.log) |
| Functional coverage | 100% of implemented transaction covergroup, 14 assertions with no reported failures | [covergroup and properties](tb/protocol.svh) |
| DUT statement / branch | 40/41 (97.56%) and 23/24 (95.83%) | [instance report](evidence/questa.log) |
| Icarus 12, seeds 1–20 | 11,200 completions including 10,000 randomized, 80 cancellations | [log](evidence/basic.log) |
| Icarus mutation suite | 10/10 detected | [fault map](docs/verification.md) |

Questa emitted one vopt-13408 warning about coverage availability for some units.
The percentages above use the named DUT instance. The aggregate including testbench
code is 77.99%. [Earlier web run](evidence/questa.png) shows the UVM summary.
The 20 seeds belong to the basic suite. The web results come from a single coverage run.

## Reproduce

* Run `make test` with Bash and Icarus 12+. Expected fatal messages occur only in the ten negative runs.
* Run `make eda` with Python 3 after editing the sources. The checked-in [playground](playground) files are ready to paste into EDA Playground.
* Select SystemVerilog, UVM 1.2 and Siemens Questa 2025.2. Use design.sv on the right, testbench.sv on the left. Add run.do to the left and enable **Use run.do Tcl file**.
* Set compile options to `-timescale 1ns/1ns +cover=sb` and run options to `-coverage`. Click Run. Check RESULT, UVM summary, assertion messages and the /tb_top/dut table.
* For a single local seed run `iverilog -g2012 -Itb -o sim rtl/*.sv tb/top.sv && vvp sim +seed=7 +n=564`. Use n >= 64.

## Interface contract

[RTL](rtl/axi4lite_master.sv) accepts a request on a rising edge with req_valid and req_ready.
The producer holds fields through acceptance. IDLE captures address, direction, data,
strobes and protection. SEND asserts AWVALID and WVALID independently until each
handshake. ACK waits for B. ADDR and DATA perform AR and R. A registered one-cycle
rsp_valid returns the two-bit response and its high bit as rsp_err. Read data is
meaningful for successful reads. A new request may be accepted during rsp_valid.
Reset is asynchronous active-low and discards outstanding work.

The test slave models 16 KiB of aligned 32-bit words. Reset clears RAM. Zero strobes
preserve all bytes. Errors leave RAM unchanged. The master forwards addresses
without decoding them. The test policy injects SLVERR and DECERR and forces DECERR
outside the window. The upstream consumer must always accept responses.

See the [verification plan](docs/verification.md) and [Arm IHI 0022H](https://developer.arm.com/documentation/ihi0022/h/).
Concurrent read/write, multiple outstanding transfers and upstream response stalls
remain extensions beyond this single-request architecture.

