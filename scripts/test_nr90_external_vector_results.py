"""Check unchanged scalar and vector GAMMLN, BETACF and FACTRL in a local NR90 ZIP."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


# Only the test harness is in this distribution. The archive supplies all
# modules, interface prototypes and procedure implementations privately.
GAMMLN = """
program test
    use nrtype, only: sp
    use nr, only: gammln
    implicit none
    real(sp) :: x(6), got(3), want(3), empty(0)
    x=[1.0_sp, 2.0_sp, 3.5_sp, 4.0_sp, 5.0_sp, 12.0_sp]
    got=gammln(x(6:2:-2)+0.0_sp)
    want=[gammln(x(6)), gammln(x(4)), gammln(x(2))]
    if (any(abs(got-want)>2.0e-6_sp)) error stop 1
    if (any(abs(got-log_gamma(x(6:2:-2)))>2.0e-6_sp)) error stop 2
    empty=gammln(pack(x,x<0.0_sp))
    print '(3f12.6)', got
end program
"""


BETACF = """
program test
    use nrtype, only: sp
    use nr, only: betacf
    implicit none
    real(sp) :: a(3), b(3), x(3), y(3), s(3)
    a=[2.0_sp, 2.5_sp, 5.0_sp]
    b=[3.0_sp, 4.5_sp, 7.0_sp]
    x=[0.2_sp, 0.45_sp, 0.7_sp]
    y=betacf(merge(a,b,x<1.0_sp),b,x+0.0_sp)
    s=[betacf(a(1),b(1),x(1)),betacf(a(2),b(2),x(2)),betacf(a(3),b(3),x(3))]
    if (any(abs(y-s)>1.0e-5_sp)) error stop 1
    print '(3f14.8)', y
end program
"""

FACTRL = """
program test
    use nrtype, only: sp
    use nr, only: factrl
    implicit none
    integer :: n(4)
    real(sp) :: y(4), z(4)
    n=[0,8,10,2]
    y=factrl(n)
    if (any(y/=[1.0_sp,40320.0_sp,3628800.0_sp,2.0_sp])) error stop 1
    n=[3,0,12,5]
    z=factrl(n)
    if (any(z/=[6.0_sp,1.0_sp,479001600.0_sp,120.0_sp])) error stop 2
    n=[1,32,9,3]
    y=factrl(n)
    if (y(1)/=1.0_sp .or. y(3)/=362880.0_sp .or. y(4)/=6.0_sp) error stop 3
    if (abs(y(2)/factrl(32)-1.0_sp)>1.0e-6_sp) error stop 4
    print '(3f12.1)',y(1),y(3),y(4)
end program
"""

def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", required=True, type=Path)
    cli.add_argument("--gnu", default="gfortran")
    args = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-vector-results-") as tmp:
        wd = Path(tmp)
        extract(args.archive.resolve(), wd)
        recipes = wd / "f90/recipes"
        common = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr")]

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=60)

        for name, deps, text in (("gammln", (), GAMMLN), ("betacf", (), BETACF),
                                 ("factrl", ("gammln",), FACTRL)):
            probe = wd / ("check_" + name + ".f90")
            probe.write_text(text, encoding="ascii")
            sources = common + [recipes / (part + ".f90") for part in (*deps, name)] + [probe]
            exe = wd / (name + "-reference.exe")
            built = run(args.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
            assert built.returncode == 0, built
            g, f = run(exe), run(args.candidate.resolve(), *sources)
            assert g.returncode == f.returncode == 0, (g, f)
            assert g.stdout == f.stdout and len(g.stdout.split()) == 3, (g, f)
            print(f"PASS unchanged {name.upper()} scalar and vector results; all displayed values match GNU")


if __name__ == "__main__":
    main()
