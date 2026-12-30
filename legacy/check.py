"""Self-check: every dropdown choice of the template exists upstream, and entrypoint.sh splits it.
    python3 legacy/check.py <upstream source tree>
"""
import os, subprocess, sys, tempfile, xml.etree.ElementTree as ET
from pathlib import Path

here = Path(__file__).resolve().parent
sys.path.insert(0, str(Path(sys.argv[1]) / "terminal"))
import setup

tables = {}
for t in (setup.QWEN4_FAMILIES, setup.OWN_PATH_FAMILIES, setup.NEMOCHONK_FAMILIES, setup.DSV41_FAMILIES, setup.HY4_FAMILIES):
    for family, d in t.items():
        tables[family] = set(d["models"])
for family in ("qwen", "swift", "coder", "unsloth", "gyro"):
    tables[family] = {m for m, d in setup.MODELS.items() if family in d.get("families", ("qwen", "swift"))}

root = ET.parse(here / "unraid" / "strata-legacy.xml").getroot()
choices = next(c for c in root.iter("Config") if c.get("Target") == "MODEL_CHOICE").get("Default").split("|")
gone = [c for c in choices if c not in ("auto", "custom") and c.partition("/")[2] not in tables.get(c.partition("/")[0], ())]
assert not gone, f"in the template but not in upstream: {gone}"

def split(choice):
    env = {"PATH": os.environ["PATH"], "MODEL_CHOICE": choice, "FAMILY": "f", "MODEL": "m", "UPSTREAM_ENTRYPOINT": "env"}
    out = subprocess.run(["sh", str(here / "entrypoint.sh")], env=env, capture_output=True, text=True, check=True).stdout
    got = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
    return got.get("FAMILY"), got.get("MODEL")

assert split("custom") == ("f", "m") and split("auto") == (None, None)
for c in choices:
    if "/" in c:
        assert split(c) == tuple(c.split("/", 1)), c
assert root.findtext("Beta") == "true" and "OWN RISK" in root.findtext("Overview"), "template lost its warning"
newest = next(l[3:].strip() for l in (here / "CHANGELOG.md").read_text().splitlines() if l.startswith("## "))
assert root.findtext("Date") == newest, f"template Date {root.findtext('Date')} != CHANGELOG {newest}"
# the diagnosis: hint and exit code after a failed start, nothing after a good one, an old log is ignored
def start(body):
    with tempfile.TemporaryDirectory() as d:
        log = Path(d, "state/strata/launch/docker.engine.log"); log.parent.mkdir(parents=True)
        log.write_text("(99 tokens fit here).\n"); os.utime(log, (0, 0))
        fake = Path(d, "up.sh"); fake.write_text("#!/bin/sh\n" + body.replace("LOG", str(log))); fake.chmod(0o755)
        env = {"PATH": os.environ["PATH"], "STRATA_DATA": d, "UPSTREAM_ENTRYPOINT": str(fake), "API_KEY": "secret-key"}
        p = subprocess.run(["sh", str(here / "entrypoint.sh"), "run"], env=env, capture_output=True, text=True, timeout=60)
        assert "secret-key" not in p.stdout + Path(d, "diagnosis.txt").read_text()
        return p.returncode, p.stdout

rc, out = start("echo 'does not fit (21504 tokens fit here).' >> LOG; exit 6")
assert rc == 6 and "Set Context to 21504" in out, out
rc, out = start("exit 6")
assert rc == 6 and "not recognised" in out and "99" not in out.split("failed")[1], out
rc, out = start("exit 0")
assert rc == 0 and "failed" not in out, out
rc, out = start("trap 'echo stopped; exit 0' TERM; kill -TERM $PPID; sleep 1 & wait; sleep 1")
assert "stopped" in out and "failed" not in out, (rc, out)

new = sorted(f"{f}/{m}" for f, ms in tables.items() for m in ms if f"{f}/{m}" not in choices)
print(f"ok: {len(choices)} choices; upstream sizes not offered: {new or 'none'}")
