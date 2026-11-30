"""A local data binding named SIZE is not a call to the intrinsic."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    src, exe = wd / "case.f90", wd / "ref.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    for decl in ("real, dimension(n) :: x,size", "real :: x(n),size(n)"):
        src.write_text(case.replace("real, dimension(n) :: x,size", decl))
        built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
        assert built.returncode == 0, built
        got, expected = run(ff, src), run(exe)
        assert got.returncode == expected.returncode == 0 and got.stdout == expected.stdout, (got, expected)
        assert got.stdout.split() == ["1", "13", "13", "13", "4"], got
    for decl in ("real :: x(n),size(n,n)", "real, target :: x(n),size(n)"):
        src.write_text(case.replace("real, dimension(n) :: x,size", decl))
        got = run(ff, "--check", src)
        assert got.returncode in (1, 2) and "Backtrace" not in got.stderr, got
print("PASS MAIN fixed SIZE data vector and genuine SIZE inquiry in separate scope")
