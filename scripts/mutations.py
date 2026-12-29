"""Inject one fault per temporary RTL copy. Require the intended checker."""
from pathlib import Path
import subprocess
import tempfile

rtl = Path("v2/master.sv").read_text()
cases = [
    ("AWADDR=addr[aw]", "AWADDR=addr[aw]^4", "AW"),
    ("ARADDR=addr[ar]", "ARADDR=addr[ar]^4", "AR"),
    ("WDATA=payload[w]", "WDATA=~payload[w]", "W"),
    ("WSTRB=mask[w]", "WSTRB=15", "W"),
    ("count<4 || pop", "count<4", "credit"),
    ("rsp_valid && rsp_ready", "rsp_valid", "credit"),
    ("rsp_err=rsp_resp[1]", "rsp_err=0", "response mismatch"),
    ("result[r]<=RDATA", "result[r]<=~RDATA", "response mismatch"),
    ("status[b]<=BRESP", "status[b]<=0", "response mismatch"),
    ("if(WVALID && WREADY)", "if(WVALID)", "issue order"),
]
with tempfile.TemporaryDirectory() as directory:
    src = Path(directory) / "mutant.sv"
    sim = Path(directory) / "sim"
    for i, (old, new, check) in enumerate(cases, 1):
        assert rtl.count(old) == 1
        src.write_text(rtl.replace(old, new))
        subprocess.run(["iverilog", "-g2012", "-Iv2", "-o", sim, src,
                        "v2/top.sv"], check=True)
        result = subprocess.run(["vvp", sim], capture_output=True, text=True, timeout=30)
        print(i, new, result.stdout.splitlines()[0])
        if result.returncode == 0 or ": " + check + "\n" not in result.stdout:
            raise SystemExit("Missing expected detection: " + check)

