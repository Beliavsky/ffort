"""Standard-input scalar transfers use the checked record callback."""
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
    data = "2,4294967297,7.5\n(1.25,-2.5),.TRUE.,'two words'\n,4/\n"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, input=data, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    build = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert build.returncode == 0, build
    f, g = run(ff, src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
    assert f.stdout.splitlines()[1:] == ["55 4 77", "end of input"], f

    for old, new in (
        ("i, big, weight", "(i), big, weight"),
        ("i, big, weight", "ios, big, weight"),
        ("i, big, weight", "i, i, weight"),
        ("integer :: i, j, k, ios", "integer, parameter :: i=8\n    integer :: j, k, ios"),
    ):
        src.write_text(source.replace(old, new, 1))
        denied = run(ff, "--check", src)
        assert denied.returncode == 1, denied
    active = source.replace("    read(*,*,iostat=ios) i, big", "    do i=1,2\n    read(*,*,iostat=ios) i, big", 1)
    active = active.replace("    if (ios /= 0) stop 1", "    end do\n    if (ios /= 0) stop 1", 1)
    src.write_text(active)
    denied = run(ff, "--check", src)
    assert denied.returncode == 1 and "active DO variable" in denied.stderr, denied
print("PASS standard scalar integer, real, complex, logical and character input, continuation, null, slash and EOF")
