# Verification plan and traceability

[UVM](../tb/agents.sv) generates one item per request. x selects operation, address,
mask, protection and error policy. y drives data. z selects independent delays.
The [bus interface](../tb/bus.sv) drives on falling edges. The slave samples rising
edges and updates its outputs with nonblocking assignments. Both flows use the same
[pin monitor and scoreboard](../tb/check.svh). A separate 4096-word model predicts
from upstream fields. Each valid cycle is checked against saved fields, including
during stalls. Responses must arrive exactly once after the matching bus transfer.
The 100-cycle watchdog is a local limit.

## Scenario index

Indices refer to issue(i) in each run. The first 64 items select directed
scenarios with randomized payloads. The remaining items use randomized controls.

| TC | Scenario | Stimulus / check |
|---|---|---|
|01|Reset|Initial clocks, VALID low|
|02|Write|47 full mask|
|03|Read|48 read data|
|04|Write/read|49–50 same word|
|05|AW first|0–15|
|06|W first|16–31|
|07|Same edge|32–47|
|08|AW stalled|16–31 hold address|
|09|W stalled|0–15 hold data|
|10|AR stalled|57 hold address|
|11|Delayed B|56 wait 15 cycles|
|12|Delayed R|57 wait 18 cycles|
|13|Byte writes|0–47 all masks per ordering|
|14|Write SLVERR|51 propagate error|
|15|Read SLVERR|53 propagate error|
|16|DECERR|54–55 outside RAM|
|17|Consecutive writes|0–47|
|18|Consecutive reads|52–53|
|19|Mixed|48–55|
|20|Reset during AW stall|58 neither accepted|
|21|Reset after W|59 address pending|
|22|Reset waiting B|60|
|23|Reset waiting R|61|
|24|Protection|0–47 cycle all eight values|
|25|Random traffic|64 onward|
|26|Long stalls|56–57|
|27|No byte enables|0,16,32 check strobes, model preserves bytes|
|28|Boundary words|62–63 zero and 0x3ffc|

Consecutive items use the sequential driver. They leave a gap before the next
acceptance. Same-edge upstream retirement and acceptance are outside this suite.
Reset phases are checked by directed stimulus and cancellation counts, separately
from transaction coverage. The covergroup samples completed transfers and crosses
operation with response and protection, and write order with mask and response.
The slave uses upstream scheduling information to arm READY. It is coupled to
this harness. There is no independent slave sequencer. B/R hold properties can
pass vacuously because the master accepts responses immediately in ACK/DATA.

## Mutation results

BUG defaults to zero. scripts/run.sh recompiles with one BUG_ID at a time.
The first failing check stops each faulty run. See [actual output](../evidence/basic.log).

| ID | Injected fault | First detection |
|---|---|---|
|1|Drop stalled AW|VALID tracking|
|2|Invert stalled WDATA|W payload|
|3|Force every byte enabled|W payload|
|4|Flip address bit 2|AW payload|
|5|Require simultaneous READY|Response order|
|6|Keep WVALID after acceptance|VALID tracking|
|7|Suppress error flag|Upstream response|
|8|Flip read bit 0|Upstream response|
|9|Assert AWVALID in reset|Reset check|
|10|Repeat response|Response timing|

During bring-up, delayed AR timed out because the slave counter never advanced.
The corrected slave decrements cr on each stalled AR edge. The initial reset check
also allows the first sampled clock for register initialization. Questa rejected a
reserved coverage bin name, now mid_d.
