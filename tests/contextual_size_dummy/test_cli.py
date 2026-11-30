"""A scalar module-subroutine formal named SIZE and its keyword call."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = """
module counts
    implicit none
contains
    subroutine twice(seed,size)
        integer,intent(in) :: seed
        integer,optional,intent(out) :: size
        if(present(size)) size=2*seed
    end subroutine
end module
program sample
    use counts, only: twice
    implicit none
    integer :: output, v(3)
    call twice(4,size=output)
    call twice(6)
    print '(2i4)',output,size(v)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    f, exe = Path(tmp)/"test.f90", Path(tmp)/"ref"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    f.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    g, r = run(exe), run(ff, f)
    assert g.returncode == r.returncode == 0 and g.stdout == r.stdout, (g, r)
    assert r.stdout.split() == ["8", "3"], r
    for bad in (
        source.replace(":: size\n", ":: size(:)\n"),
        source.replace(":: size\n", ":: size, not_a_formal\n"),
    ):
        f.write_text(bad)
        r = run(ff, "--check", f)
        assert r.returncode in (1, 2) and "Backtrace" not in r.stderr, r
print("PASS contextual SIZE dummy, keyword dispatch, optional omission and intrinsic in a separate scope")
