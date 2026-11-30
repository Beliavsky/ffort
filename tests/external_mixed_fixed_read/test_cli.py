"""Read a single CHARACTER tail after advancing integer fields."""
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
    src, data, exe = wd / "example.f90", wd / "example.dat", wd / "gnu-reference.exe"
    data.write_bytes(b"12 31   -1  Short\n")

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    build = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert build.returncode == 0, build
    f, g = run(ff, "--resource", f"example.dat={data}", src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == "12 31 -1   Short     \n", (f, g)
    for old, new in (
        ("(i2,i3,i5,a)", "(a,i2,i3,i5)"),
        ("(i2,i3,i5,a)", "(i2,i3,i5,a,a)"),
        ("(i2,i3,i5,a)", "(i2,i3,i5,a2)"),
        ("i,j,k,summary\n    print", "i,j,summary,k\n    print"),
        ("i,j,k,summary\n    print", "i,j,k,(summary)\n    print"),
    ):
        src.write_text(source.replace(old,new,1))
        assert run(ff,"--check",src).returncode == 1
print("PASS a widthless CHARACTER tail after three fixed integer fields")
