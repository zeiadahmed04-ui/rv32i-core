#!/usr/bin/env python3
"""Run all tb/programs/*.s in every mode, merge coverage, print a summary."""
import argparse, glob, os, re, shutil, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument("--sim", default="obj_dir_cov/Vtb_core")
ap.add_argument("--trap-vector", default="0x100")
a = ap.parse_args()

shutil.rmtree("coverage_out", ignore_errors=True)
os.makedirs("coverage_out")
failed, dats = [], []
for prog in sorted(glob.glob("tb/programs/*.s")):
    for mode in ([], ["+STATIC"], ["+IDEAL"], ["+REMAP"]):
        if os.path.exists("coverage.dat"):
            os.remove("coverage.dat")
        r = subprocess.run([sys.executable, "sw/run_test.py", prog, "--sim", a.sim,
                            "--trap-vector", a.trap_vector, *mode],
                           capture_output=True, text=True)
        if r.returncode:
            failed.append(f"{prog} {' '.join(mode)}")
            print(r.stdout[-1500:], r.stderr[-1500:])
        if os.path.exists("coverage.dat"):
            dats.append(f"coverage_out/{len(dats):03d}.dat")
            os.replace("coverage.dat", dats[-1])

total = len(glob.glob("tb/programs/*.s")) * 4
print(f"tests: {total - len(failed)}/{total} passed")
for f in failed:
    print("  FAIL", f)
if not dats:
    sys.exit("ERROR: no coverage data was written")

# Each record is: C '<\x01key\x02value...>' <count>
hits = {}
for d in dats:
    for line in open(d, encoding="utf-8", errors="replace"):
        m = re.match(r"C '(.*)' (\d+)$", line.rstrip("\n"))
        n = m and re.search(r"(c_(?:haz|br|exc|mem)_\w+)", m.group(1))
        if n:
            hits[n.group(1)] = hits.get(n.group(1), 0) + int(m.group(2))
if not hits:
    sys.exit("ERROR: no cover points found in coverage data")

with open("coverage_out/summary.txt", "w") as out:
    for name in sorted(hits):
        print(f"{name:28s} {hits[name]:8d}{'' if hits[name] else '   <-- NOT HIT'}", file=out)
    done = sum(1 for v in hits.values() if v)
    print(f"functional coverage: {done}/{len(hits)} points hit", file=out)
print(open("coverage_out/summary.txt").read(), end="")
sys.exit(1 if failed else 0)
