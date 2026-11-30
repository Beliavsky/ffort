"""Bind a procedure-local USE of a standalone scalar subroutine interface."""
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

with tempfile.TemporaryDirectory() as d:
    wd = Path(d)
    f, exe = wd / "case.f90", wd / "gnu.exe"
    def run(*args):
        return subprocess.run(args,cwd=wd,capture_output=True,text=True,timeout=30)
    f.write_text(source)
    built = run(gnu,"-std=f2018","-fcheck=all",f,"-o",exe)
    assert built.returncode == 0, built
    actual, expected = run(ff,f), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout == "12\n", (actual,expected)
    for variant in (
        source.replace("    use arithmetic_api, only: offset\n", ""),
        source.replace("    use arithmetic_api, only: offset\n", "").replace(
            "program demo\n", "program demo\n    use arithmetic_api, only: offset\n", 1),
        source.replace("    implicit none\n    integer, intent(in) :: x","    implicit none\n    integer :: offset\n    integer, intent(in) :: x"),
        source.replace("            integer, intent(out) :: b","            real, intent(out) :: b"),
        source.replace("    integer, intent(out) :: b\n    b=a+7","    integer, intent(inout) :: b\n    b=a+7"),
        source.replace("\nsubroutine offset(a,b)\n", "\nsubroutine other(a,b)\n"),
    ):
        f.write_text(variant)
        out=run(ff,"--check",f)
        assert out.returncode == 1, out
print("PASS procedure-local external interface and keyword binding; reject missing, conflicting, or mismatched interfaces")
