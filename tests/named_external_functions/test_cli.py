"""Compare required scalar numeric generic external functions with gfortran."""

import argparse
from pathlib import Path
import subprocess
import tempfile

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("--candidate", type=Path, required=True)
cli.add_argument("--gnu", type=Path, required=True)
args = cli.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd / "example.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    f.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, f), run(exe)
    assert actual.returncode == expected.returncode == 0, (actual, expected)
    assert actual.stdout.split() == expected.stdout.split() == ["25"], (actual, expected)
    for bad in (
        source.split("\n! This two-argument specific")[0],  # Missing unselected body.
        source.replace("compute(10.0, y=2.0)", "compute(10.0, y=2.0_8)"),
        source.replace("compute(10.0, y=2.0)", "compute(10.0, t=2.0)"),
        source.replace("use scalar_interfaces, only: compute", ""),
        source.replace("    real(8) :: compute_r8\n    compute_r8", "    real(4) :: compute_r8\n    compute_r8"),
        source.replace("        function compute_i(x)", "        subroutine compute_i(x)", 1)
              .replace("            integer :: compute_i\n        end function", "        end subroutine", 1),
        source.replace("    delta = x-y", "    x = y\n    delta = x-y"),
    ):
        f.write_text(bad)
        denied = run(ff, "--check", f)
        assert denied.returncode == 1 and "Backtrace" not in denied.stderr, denied
print("PASS named external numeric functions, reordered keywords, nested calls and closed group guards")
