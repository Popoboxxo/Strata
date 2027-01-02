"""Self-check: every dropdown choice of the template exists upstream, and entrypoint.sh splits it.
    python3 legacy/check.py <upstream source tree>
"""
import os, subprocess, sys, tempfile, xml.etree.ElementTree as ET
from pathlib import Path

here = Path(__file__).resolve().parent
sys.path.insert(0, str(Path(sys.argv[1]) / "terminal"))
import setup

tables = {}
for t in (setup.QWEN4_FAMILIES, setup.OWN_PATH_FAMILIES, setup.NEMOCHONK_FAMILIES, setup.DSV41_FAMILIES, setup.HY4_FAMILIES, setup.GLIMMER_FAMILIES):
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
newest = next(l for l in (here / "CHANGELOG.md").read_text().splitlines() if l.startswith("## "))
newest = newest.partition("(")[2].rstrip(")")
assert newest in root.findtext("Changes").splitlines()[0], "template Changes does not start with the newest entry"
assert root.findtext("Date") == newest, f"template Date {root.findtext('Date')} != CHANGELOG {newest}"
# the diagnosis: hint and exit code after a failed start, nothing after a good one, an old log is ignored
def start(body):
    with tempfile.TemporaryDirectory() as d:
        log = Path(d, "state/strata/launch/docker.engine.log"); log.parent.mkdir(parents=True)
        log.write_text("(99 tokens fit here).\n"); os.utime(log, (0, 0))
        fake = Path(d, "up.sh"); fake.write_text("#!/bin/sh\n" + body.replace("LOG", str(log))); fake.chmod(0o755)
        env = {"PATH": os.environ["PATH"], "STRATA_DATA": d, "UPSTREAM_ENTRYPOINT": str(fake), "API_KEY": "secret-key",
               "STRATA_COMPONENTS_DIR": os.environ.get("STRATA_COMPONENTS_DIR", d)}
        p = subprocess.run(["sh", str(here / "entrypoint.sh"), "run"], env=env, capture_output=True, text=True, timeout=60)
        assert "secret-key" not in Path(d, "diagnosis.txt").read_text()     # the live log is upstream's own output
        return p.returncode, p.stdout

rc, out = start("echo 'does not fit (21504 tokens fit here).' >> LOG; exit 6")
assert rc == 6 and "Set Context to 21504" in out, out
rc, out = start("exit 6")
assert rc == 6 and "not recognised" in out and "99" not in out.split("failed")[1], out
rc, out = start('echo "strata: the disk said no"; echo "API key $API_KEY abcdefghijklmnopqrstuvwxyz012345" >&2; exit 6')
report = out.split("the start failed")[1]
assert rc == 6 and "the disk said no" in report and "secret-key" not in report and "abcdefghijklmnop" not in report, out
rc, out = start('(sleep 30 &) ; echo "No space left"; exit 1')          # a process left behind must not hang the report
assert rc == 1 and "disk is full" in out, out
with tempfile.TemporaryDirectory() as comp:
    for d in ("engine/0.1.98-linux", "shapes/q4_lite/engine/0.1.98-linux"):
        Path(comp, d).mkdir(parents=True)
    os.environ["STRATA_COMPONENTS_DIR"] = comp
    rc, out = start("exit 132")
    assert "Engines:  main 0.1.98; q4_lite 0.1.98" in out and "does not have" in out, out
    Path(comp, "shapes/q4_lite/engine/0.1.99-linux").mkdir()
    rc, out = start("exit 6")
    assert "q4_lite 0.1.98 0.1.99" in out and "STRATA_UPDATE_FEED" in out, out
    del os.environ["STRATA_COMPONENTS_DIR"]
rc, out = start("exit 0")
assert rc == 0 and "failed" not in out, out
rc, out = start("trap 'echo stopped; exit 0' TERM; kill -TERM $PPID; sleep 1 & wait; sleep 1")
assert "stopped" in out and "failed" not in out, (rc, out)

# profiles: only template choices, none and empty replace nothing, an unknown name stops the start
def profile(name, **fields):
    env = {"PATH": os.environ["PATH"], "STRATA_LEGACY_PROFILE": name, "UPSTREAM_ENTRYPOINT": "env", **fields}
    p = subprocess.run(["sh", str(here / "entrypoint.sh")], env=env, capture_output=True, text=True)
    return p.returncode, dict(l.split("=", 1) for l in p.stdout.splitlines() if "=" in l and not l.startswith("["))

mine = {"MODEL_CHOICE": "qwen36/Q8_0", "CONTEXT": "8k", "MODEL_PATH": "/data/x"}
for name in ("", "none"):
    rc, got = profile(name, **mine)
    assert rc == 0 and got["CONTEXT"] == "8k" and got["MODEL"] == "Q8_0" and got["MODEL_PATH"] == "/data/x", name
fields = {c.get("Target"): c.get("Default").split("|") for c in root.iter("Config")}
for name in fields["STRATA_LEGACY_PROFILE"][1:]:
    rc, got = profile(name, **mine)
    assert rc == 0 and "MODEL_PATH" not in got, name
    assert f'{got["FAMILY"]}/{got["MODEL"]}' in choices, name
    for key in ("CONTEXT", "KV", "DRAFTING", "VISION", "PARALLEL"):
        assert got[key] in fields[key], (name, key, got.get(key))
assert profile("nope")[0] == 2

# each model gets its own preset; "docker" stays with the model that has it, a PRESET of the user wins
def preset(saved, launch=False, **env):
    with tempfile.TemporaryDirectory() as d:
        if launch:
            log = Path(d, "state/strata/launch/docker.json"); log.parent.mkdir(parents=True); log.write_text("{}")
        fake = Path(d, "strata"); fake.write_text(f"#!/bin/sh\ncat <<'EOF'\n{saved}\nEOF\n"); fake.chmod(0o755)
        up = Path(d, "up.sh"); up.write_text("#!/bin/sh\nenv\n"); up.chmod(0o755)
        env = {"PATH": os.environ["PATH"], "STRATA_DATA": d, "STRATA_CLI": str(fake), "UPSTREAM_ENTRYPOINT": str(up), **env}
        out = subprocess.run(["sh", str(here / "entrypoint.sh"), "run"], env=env, capture_output=True, text=True, check=True).stdout
        return dict(l.split("=", 1) for l in out.splitlines() if "=" in l).get("PRESET")

empty = '{"presets": []}'
glimmer = '{"presets": [{"name": "docker", "family": "glimmer", "model": "GSQ-RCO-IQ2_XS"}]}'
ornith = {"MODEL_CHOICE": "ornith/Q4_K_M"}
assert preset(empty, **ornith) is None                                        # new installation
assert preset(glimmer, True, MODEL_CHOICE="glimmer/GSQ-RCO-IQ2_XS") is None   # unchanged, and switching back
assert preset(glimmer, True, MODEL_CHOICE="custom", MODEL="gsq-rco-iq2_xs") is None
assert preset(glimmer, True, **ornith) == "ornith-q4_k_m"
assert preset(glimmer, STRATA_LEGACY_PROFILE="pascal-5gb-ornith") == "ornith-q4_k_m"
assert preset(empty, True, **ornith) == "ornith-q4_k_m"                       # saved launch without a preset
assert preset(glimmer, MODEL_CHOICE="custom", FAMILY="qwen36") == "qwen36"
assert preset(glimmer, True, PRESET="mine", **ornith) == "mine"
assert preset(glimmer, True, MODEL_CHOICE="auto") is None and preset(glimmer, True, MODEL_CHOICE="custom") is None
assert preset("broken", True, **ornith) is None

# the TrueNAS compose files offer nothing the template does not
import re
for compose in sorted((here / "truenas").glob("compose*.yaml")):
    text = compose.read_text()
    for key in ("MODEL_CHOICE", "CONTEXT", "KV", "DRAFTING", "VISION", "PARALLEL"):
        value = re.search(rf'^      {key}: "([^"]*)"', text, re.M).group(1)
        allowed = next(c for c in root.iter("Config") if c.get("Target") == key).get("Default").split("|")
        assert value in allowed, f"{compose.name} {key}={value} is not a template choice"
# the selected value shown in the template is one of its own choices
for c in root.iter("Config"):
    choices_attr = c.get("Default") or ""
    if "|" in choices_attr:
        assert (c.text or "").strip() in choices_attr.split("|"), f"template {c.get('Target')}={c.text!r} is not one of its choices"

# strata-clean: lists without deleting, keeps what a running command line or its config names, deletes the rest
with tempfile.TemporaryDirectory() as d:
    for f in ("models/Run.A-Q4/w", "models/cfg-only/w", "models/Old-Q8/w", "packs/old-q8/t", "packs/run.a-q4/t"):
        p = Path(d, "Strata-data", f); p.parent.mkdir(parents=True, exist_ok=True); p.write_text("x")
    cfg = Path(d, "strata-run.json"); cfg.write_text(f'{{"args": ["{d}/Strata-data/models/cfg-only/w"]}}')
    Path(d, "proc/7").mkdir(parents=True)
    Path(d, "proc/7/cmdline").write_text("\0".join(["strata", "--native", f"{d}/Strata-data/models/Run.A-Q4/w", str(cfg)]) + "\0")
    def clean(*args, proc="proc", answer=""):
        env = {"PATH": os.environ["PATH"], "STRATA_DATA": d, "PROC_DIR": str(Path(d, proc))}
        return subprocess.run(["sh", str(here / "strata-clean"), *args], env=env, input=answer, capture_output=True, text=True)
    kept = lambda: sorted(p.name for p in Path(d, "Strata-data/models").iterdir())
    all3 = ["Old-Q8", "Run.A-Q4", "cfg-only"]
    assert "in use" in clean().stdout and kept() == all3
    assert clean("Run.A-Q4", "--yes").returncode == 1 and clean("../..", "--yes").returncode == 2
    assert clean("--unused", "--yes", proc="none").returncode == 1 and clean("--unused", "--yes", "--force", proc="none").returncode == 1
    assert clean("Old-Q8", answer="n\n").returncode == 0 and kept() == all3
    assert clean("--unused", "--yes").returncode == 0 and kept() == ["Run.A-Q4", "cfg-only"]
    assert not Path(d, "Strata-data/packs/old-q8").exists() and Path(d, "Strata-data/packs/run.a-q4").exists()

new = sorted(f"{f}/{m}" for f, ms in tables.items() for m in ms if f"{f}/{m}" not in choices)
print(f"ok: {len(choices)} choices; upstream sizes not offered: {new or 'none'}")
