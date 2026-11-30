"""Only a directly imported, public module procedure may be called."""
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

with tempfile.TemporaryDirectory() as dirname:
    root = Path(dirname)
    path = root / "case.f90"
    exe = root / "gnu-output.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=root, capture_output=True, text=True, timeout=30)

    for value in (3, 0):
        path.write_text(source.replace("convert(3)", f"convert({value})"))
        c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
        assert c.returncode == 0, c
        f, g = run(ff, path), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
        if value:
            assert f.stdout.split() == ["9"], f
        else:
            assert f.stdout.splitlines() == ["zero rejected"], f
            assert "STOP invalid input" in f.stderr and "STOP invalid input" in g.stderr, (f, g)

    alternative = ("module replacement\ncontains\ninteger function add_offset(value)\n"
                   "integer,intent(in)::value\nadd_offset=value-10\nend function\nend module\n")
    for x in (
        source.replace("public :: reject, add_offset", "public :: reject"),
        source.replace("only : reject, add_offset", "only : reject"),
        source.replace("    implicit none\n    integer, intent(in) :: value\n    if",
                       "    implicit none\n    integer :: reject\n    integer, intent(in) :: value\n    if"),
        source.replace("    use model_services, only : reject, add_offset\n", "")
              .replace("program demonstration\n", "program demonstration\n    use model_services, only : reject, add_offset\n"),
        alternative + source.replace("    use model_services, only : reject, add_offset\n",
                                     "    use model_services, only : reject, add_offset\n"
                                     "    use replacement, only : add_offset\n"),
    ):
        path.write_text(x)
        f = run(ff, "--check", path)
        assert f.returncode != 0, f
print("PASS standalone procedure-local module function, subroutine and STOP; no private, conflicting or MAIN-only imports")
