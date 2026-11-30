"""Check POSIX CLI association of read-only legacy assumed-size function dummies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda s: Path(s).resolve())
parser.add_argument("--gnu", required=True, type=lambda s: Path(s).resolve())
args = parser.parse_args()
src = Path(__file__).resolve().with_name("case.f90")

with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, text=True, timeout=30)

    exe = work / "ref"
    build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", src, "-o", exe)
    assert build.returncode == 0, build
    ref, check = run(exe), run(args.candidate, src)
    assert ref.returncode == check.returncode == 0, (ref, check)
    assert ref.stdout.split() == check.stdout.split() == ["21", "5", "0"], (ref, check)
    print("PASS: negative stride, shared readonly actual, zero elements")

    program = src.read_text()
    for label, statement in [("array", "x(1)=0d0"), ("count", "n=1")]:
        bad = work / (label + ".f90")
        bad.write_text(program.replace("        z=0d0", "        " + statement + "\n        z=0d0"))
        rejected = run(args.candidate, "--check", bad)
        assert rejected.returncode != 0 and not rejected.stdout, rejected
        print("PASS: rejects", label, "write in checked leaf")

    bounds = work / "bounds.f90"
    bounds.write_text(program.replace("dot_stride(2,x,2,y,-1)", "dot_stride(3,x,2,y,-1)"))
    rejected = run(args.candidate, bounds)
    assert rejected.returncode != 0 and ("outside" in rejected.stderr or "bound" in rejected.stderr), rejected
    print("PASS: rejects access beyond private backing extent")
