"""Compare original incomplete-gamma and beta array results with gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


PROBE = """
program compare
    use nrtype, only: sp
    use nr, only: gammq, betai
    implicit none
    real(sp) :: a(3),b(3),x(3),q(3),p(3)
    a=3.0_sp
    x=[0.0_sp,1.0_sp,5.0_sp]
    q=gammq(a,x)
    if(any(abs(q-[1.0_sp,2.5_sp/exp(1.0_sp),18.5_sp/exp(5.0_sp)])>3e-6_sp)) error stop 1
    a=2.0_sp; b=3.0_sp
    x=[0.0_sp,0.25_sp,1.0_sp]
    p=betai(a,b,x)
    if(any(abs(p-[0.0_sp,0.26171875_sp,1.0_sp])>3e-6_sp)) error stop 2
    print '(3f12.6)',q
    print '(3f12.6)',p
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", default="gfortran")
    a = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-masked-probability-") as tmp:
        root = Path(tmp)
        extract(a.archive.resolve(), root)
        p = root / "f90/recipes"
        driver = root / "probe.f90"
        driver.write_text(PROBE, encoding="ascii")
        names = ("nrtype", "nrutil", "nr", "betacf", "betai", "gammln", "gcf", "gser", "gammq")
        sources = [p / (n + ".f90") for n in names] + [driver]
        exe = root / "reference"

        def run(*argv):
            return subprocess.run(argv, cwd=root, capture_output=True, text=True, timeout=45)

        built = run(a.gnu, "-std=legacy", "-fcheck=all", "-fwrapv",
                    "-ffpe-trap=invalid,zero,overflow", *sources, "-o", exe)
        assert built.returncode == 0, built
        expected, got = run(exe), run(a.candidate.resolve(), *sources)
        assert expected.returncode == got.returncode == 0 and expected.stdout == got.stdout, (expected,got)
        assert len(got.stdout.split()) == 6, got
        print("PASS unchanged vector GAMMQ and BETAI, both gamma branches and masked endpoints")


if __name__ == "__main__":
    main()
