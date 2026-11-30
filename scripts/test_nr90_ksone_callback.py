"""Compare the unchanged Numerical Recipes KSONE with small authored callbacks."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def witness(points, cdf):
    values = ", ".join(points)
    n = len(points)
    return f"""program witness
    use nrtype
    use nr, only: ksone
    implicit none
    real(sp) :: x({n}), d, p
    interface
        function cdf(x)
            use nrtype
            implicit none
            real(sp), intent(in), dimension(:) :: x
            real(sp), dimension(size(x)) :: cdf
        end function
    end interface
    x = [{values}]
    call ksone(x,cdf,d,p)
    print '({n}f9.4)', x
    print '(2es18.9)', d,p
end program

function cdf(x)
    use nrtype
    implicit none
    real(sp), intent(in), dimension(:) :: x
    real(sp), dimension(size(x)) :: cdf
    cdf = {cdf}
end function
"""


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--gnu", required=True)
    p.add_argument("--candidate", required=True, type=Path)
    args = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-ksone-callback-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipe = root / "f90/recipes"
        sources = [recipe / f"{name}.f90" for name in ("nrtype", "nrutil", "nr", "probks", "sort", "ksone")]
        src = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=45)

        for name, points, cdf in [
            ("identity", ("0.75_sp", "0.25_sp", "0.5_sp"), "x"),
            ("normal CDF", ("2.0_sp", "-1.0_sp", "0.0_sp", "-2.0_sp", "1.0_sp"), "0.5_sp*(1.0_sp+erf(x))"),
        ]:
            src.write_text(witness(points, cdf), encoding="ascii")
            built = run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, src, "-o", exe)
            assert built.returncode == 0, built
            actual, reference = run(args.candidate.resolve(), *sources, src), run(exe)
            assert actual.returncode == reference.returncode == 0, (actual, reference)
            assert actual.stdout == reference.stdout, (actual.stdout, reference.stdout)
            print(f"PASS original KSONE with {name}: byte-identical sorted values, D and p")


if __name__ == "__main__":
    main()
