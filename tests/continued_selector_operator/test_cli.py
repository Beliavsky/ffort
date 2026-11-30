"""Arithmetic in a continued gather ignores unrelated punctuation at the same column."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
first = "    answer = dot_product(samples(mod(center-indexes-1+n,n)+1),weight) + &"
tail = "dot_product(samples(mod(center+indexes-1,n)+1),weight)"
second = " " * (first.index("+n") - tail.index(",n")) + tail
assert first.index("+n") == second.index(",n")
source = f"""
program continued_selector
    implicit none
    integer, parameter :: n=8
    integer :: indexes(2), center
    real :: samples(n), weight(2), answer
    samples=[1.0,2.0,3.0,4.0,5.0,6.0,7.0,8.0]
    weight=1.0
    indexes=[1,2]
    center=3
{first}
{second}
    if(answer/=12.0)error stop 1
    print '(i4)',int(answer)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    path, exe = Path(tmp)/"test.f90", Path(tmp)/"gnu"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=40)

    path.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
    assert built.returncode == 0, built
    g, f = run(exe), run(ff, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["12"], f
print("PASS continued vector selector plus versus comma at the same logical column")
