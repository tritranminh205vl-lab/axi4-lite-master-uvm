from pathlib import Path

root = Path(__file__).resolve().parents[1]
out = root / "v2/playground"
out.mkdir(exist_ok=True)
src = (root / "v2/top.sv").read_text()
for name in ["bus.sv", "agents.sv", "check.svh", "protocol.svh"]:
    src = src.replace(f'`include "{name}"', (root / "v2" / name).read_text())
(out / "testbench.sv").write_text("`define UVM_RUN\n" + src)
(out / "design.sv").write_text((root / "v2/master.sv").read_text())

