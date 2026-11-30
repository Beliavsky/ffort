"""An external procedure may use its own imported default LOGICAL kind."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as directory:
    wd = Path(directory)
    src, exe = wd / "example.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    for use in ("use representations", "use representations, only: lgt"):
        src.write_text(source.replace("use representations", use, 1))
        build = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
        assert build.returncode == 0, build
        f, g = run(ff, src), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == "T F\n", (f, g)
    for case in (
        source.replace("    use representations\n", "")
              .replace("program probe_logical_kind\n", "program probe_logical_kind\n    use representations\n", 1),
        source.replace("kind(.true.)", "8"),
        source.replace("integer, parameter :: lgt", "integer :: lgt"),
        source.replace("    integer, parameter :: lgt", "    private\n    integer, parameter :: lgt"),
    ):
        src.write_text(case)
        assert run(ff, "--check", src).returncode != 0
print("PASS default LOGICAL kind through the external procedure's own bare and ONLY USE")
