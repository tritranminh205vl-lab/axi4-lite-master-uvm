# V2 · Four outstanding AXI4-Lite transfers

**[Run Version 2 on EDA Playground](https://www.edaplayground.com/x/Th6R)** with Siemens Questa 2025.2 and UVM 1.2.

[Master](master.sv) · [UVM agents](agents.sv) · [BFMs](bus.sv) · [Scoreboard](check.svh) · [SVA and coverage](protocol.svh) · [EDA files](playground)

## Using the master

Supply 32-bit aligned requests with req_valid high until req_ready.
The new input rsp_ready consumes the oldest completed result on a rising edge
with rsp_valid. Tie it high for an always-ready consumer. Write responses
return zero data. Both directions return the AXI response code and bit 1 as
rsp_err. Reset cancels all slots. Reset both endpoints together.

Four slots are shared across directions. AW, W and AR independently select
the oldest slot needing each transfer. A stalled channel retains its selection
while the others move. A B response fills the oldest write slot with both
handshakes complete. R fills the oldest issued read. Both may complete together.
The head retires in upstream acceptance order. A stalled result stays in its slot.
A full queue can reuse the retiring slot on that same edge.

Ordered retirement does not impose memory ordering across AXI read and write
channels. Wait for a successful write response before issuing a dependent read.
For example, a stalled W can let AR reach the slave before the write takes effect.
The test RAM commits a successful write when both halves arrive, then samples
any AR accepted on that edge. Addresses below 0x3000 succeed, 0x3000–0x3fff
return SLVERR and higher addresses return DECERR. Reset clears the RAM.
The error regions and write-first collision rule belong to this test slave.

## Verification

Two channel_agent instances each own a sequencer, stream and driver. The
upstream driver holds blocked requests and randomizes response acceptance.
The slave driver samples AXI pins, buffers AW and W separately, and uses its
own random policy for READY and response scheduling. The directed prefix
shares a scenario selector. The passive checker tracks accepted upstream
items and two independent queues of indices. It predicts from request fields,
models bus-time memory effects, checks AXI response order, and demands a
complete drain. A stall lasting over 500 cycles trips the test watchdog.

| Stimulus | Required observation |
|---|---|
| Three four-entry resets | Flush after AW-only, W-only and pending responses |
| Hold all request channels then release reads first | Younger R completes before the oldest write |
| Block upstream through cycle 100 | Stable data and status under backpressure |
| Continuous traffic | Fully occupied queue retires and refills on one edge |
| Independent policies | Two reads and two writes in flight, simultaneous B and R |
| 20 local seeds | Each must hit all concurrency counters and drain cleanly |
| [Ten mutations](../scripts/mutations.py) | Each must fail its designated checker |

The covergroup checks occupancy, masks, op x protection, response codes,
B/R activity, upstream handshakes and reset schedule. Independent counters
gate acceptance of concurrency scenarios. READY is asserted for every
eligible B/R slot, so slave response stall assertions may be vacuous.
The bench uses a shared SystemVerilog checker in both simulation modes.

## Reproduce from the repository root

Run `make test-v2` with Bash, Python 3 and Icarus 12. Run `make eda-v2` after
source changes. On EDA Playground choose SystemVerilog, UVM 1.2, Siemens
Questa 2025.2. Use the three files in [playground](playground), enable
**Use run.do Tcl file**, set compile options to `-timescale 1ns/1ns +cover=sb`
and run options to `-coverage`. The web simulation is separate from CI.

## Recorded evidence

[Questa console](../evidence/questa-v2.log) reports 10,064 completions,
12 cancellations, 0 UVM warnings/errors/fatals and 100% of the implemented
functional covergroup. DUT statements 65/65 and branches 27/27. Aggregate
coverage including verification code is 82.13%. vopt-13408 warns that some
units lack coverage instrumentation. No assertion failure was reported.

| Counter | Observed | Unit |
|---|---:|---|
| Full | 26,461 | cycles |
| Overlapping read/write | 7,482 | cycles |
| Two pending in each direction | 230 | cycles |
| Simultaneous B and R | 745 | cycles |
| Upstream stalled | 9,992 | cycles |
| Read completed ahead of blocked head | 405 | transfers |
| Full queue refill | 10,060 | transfers |

[Icarus log](../evidence/v2.log) records 201,280 completions, 240 cancellations
and ten expected failures from isolated temporary RTL mutations. The log's
FATAL lines are checked against the expected reason by the mutation runner.
