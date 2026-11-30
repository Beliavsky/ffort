"""Check unrenamed procedure-local module data USE and scope isolation."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("local-use.f90").read_text(encoding="utf-8")
local_use = "use, non_intrinsic :: store, only: dp, n, order"

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "local-use.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    compiler = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert compiler.returncode == 0, compiler
    gnu, candidate = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert gnu.stdout == candidate.stdout, (gnu, candidate)
    assert candidate.stdout.split() == ["14.0", "99", "26.0"]

    invalid = [
        (source.replace(local_use, local_use + ", secret"), "directly declared public entity"),
        (source.replace(local_use, "use store"), "requires ONLY"),
        (source.replace(local_use, local_use.replace("dp,", "local_dp => dp,")), "renames are unsupported"),
        (source.replace("real(dp), intent(out) :: x", "real(dp), intent(out) :: x\n        integer :: order"),
         "conflicts with a procedure-local USE"),
        (source.replace("x = n\n", "x = order(1)\n"), "order")
    ]
    for text, expected in invalid:
        path.write_text(text, encoding="utf-8")
        candidate = run(args.candidate, "--check", path)
        assert candidate.returncode and expected.lower() in candidate.stderr.lower(), candidate
