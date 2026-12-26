"""Generate (do not vendor) an opt-in AArch64 Docker seccomp profile for nested bubblewrap."""
import hashlib
import json
from pathlib import Path
import urllib.request

commit = "9ee3204f0d0cfa19ca2c6a7b0fcf5a2b353954ae"
url = f"https://raw.githubusercontent.com/moby/profiles/{commit}/seccomp/default.json"
with urllib.request.urlopen(url, timeout=25) as response:
    source = response.read()
if hashlib.sha256(source).hexdigest() != "3320527d4568265ac97a077609b1bfd4cfd0d789eeb9239b7e094b1526675406":
    raise SystemExit("Moby profile digest mismatch")
profile = json.loads(source)
if profile["defaultAction"] != "SCMP_ACT_ERRNO":
    raise SystemExit("Unexpected default policy")

def allow_flagged(name, flags):
    profile["syscalls"].append(dict(
        names=[name], action="SCMP_ACT_ALLOW",
        args=[dict(index=0, value=flags, op="SCMP_CMP_EQ")],
    ))

# Only the tested namespace combinations. Keep restrictions on setns and clone3.
USER, NS, IPC, NET, PID = 0x10000000, 0x20000, 0x8000000, 0x40000000, 0x20000000
for pid in (0, PID):
    for net in (0, NET):
        allow_flagged("clone", USER | NS | IPC | net | pid | 17)
allow_flagged("unshare", USER)
profile["syscalls"].append(dict(names=["mount", "umount2", "pivot_root"], action="SCMP_ACT_ALLOW"))
dest = Path(__file__).with_name("seccomp.json")
dest.write_text(json.dumps(profile, indent=2) + "\n", encoding="utf-8")
print("Generated", dest.name, hashlib.sha256(dest.read_bytes()).hexdigest())
