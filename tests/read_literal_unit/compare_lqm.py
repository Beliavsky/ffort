"""Optional end-to-end comparison using the two original LQM source files.

The demonstration expects a data file that is not in the source bundle. Use a
deterministic, synthetic 32-row substitute rather than editing either source.
"""
import argparse
import random
import re
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
parser.add_argument("module", type=Path, help="path to the original lsq_miller.f90")
parser.add_argument("driver", type=Path, help="path to the original xlsq_miller.f90")
args = parser.parse_args()
ffort, compiler, module, driver = (
    p.resolve() for p in (args.candidate, args.gnu, args.module, args.driver)
)
name = "sim_reg_1000_esd_1.dat"

with tempfile.TemporaryDirectory() as temp:
    rng = random.Random(5781)
    with Path(temp, name).open("w", encoding="ascii", newline="\n") as handle:
        handle.write("synthetic validation only\nheader line 2\nheader line 3\nheader line 4\n")
        handle.write("STATE A B C D E F G Y\n")
        for j in range(32):
            x = [rng.uniform(1, 20) for _ in range(7)]
            y = 8.0 + 1.4 * x[1] - 2.1 * x[3] + 0.6 * x[4] + 0.7 * x[6] + rng.uniform(-5, 5)
            handle.write(f"{j:02d} " + " ".join(f"{v:.5f}" for v in [*x, y]) + "\n")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=90)

    source_check = run(ffort, "--check", module, driver)
    assert source_check.returncode == 0, source_check
    built = run(compiler, "-std=f2018", "-fcheck=all", module, driver, "-o", "gnu")
    assert built.returncode == 0, built
    gnu = run("./gnu")
    candidate = run(ffort, "--resource", f"{name}={name}", module, driver)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert re.search(r"#obs =\s+32\s*\n", candidate.stdout), candidate
    assert "(2) finished xlsq_miller.f90" in candidate.stdout, candidate

    def normalize(output):
        # Only list-directed integer fields lack GNU's column padding.
        return re.sub(r"(#variables =|#obs =|removing variable in position) +([0-9]+)", r"\1 \2", output)

    assert normalize(gnu.stdout) == normalize(candidate.stdout), (gnu, candidate)
    print("PASS: original LQM sources, 32 synthetic observations, full stdout agrees except list-directed padding")
