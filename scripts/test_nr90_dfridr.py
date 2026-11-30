"""Compare unchanged Numerical Recipes DFRIDR and its stock driver with gfortran."""
import argparse
from decimal import Decimal
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program compare_derivative
    use nr, only: dfridr
    implicit none
    interface
        function tangent(t)
            real, intent(in) :: t
            real :: tangent
        end function
    end interface
    real :: value, err
    value = dfridr(tangent, 0.3, 0.05, err)
    print '(2es19.9)', value, err
    value = dfridr(tangent, 0.6, 0.03, err)
    print '(2es19.9)', value, err
end program
function tangent(t)
    implicit none
    real, intent(in) :: t
    real :: tangent
    tangent = tan(t)
end function
"""


def canonical(text):
    prompts = []
    rows = []
    for raw in text.splitlines():
        parts = raw.decode("ascii").split()
        if parts and parts[0] == "DFRIDR=":
            assert len(parts) == 4, parts
            rows.append(tuple(Decimal(x) for x in parts[1:]))
            prompts.append("DFRIDR=")
        else:
            prompts.append(" ".join(parts))
    return prompts, rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-dfridr-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        src = root / "f90" / "recipes"
        files = [src / (name+".f90") for name in ("nrtype", "nrutil", "nr", "dfridr")]
        direct = root / "direct.f90"
        direct.write_text(DRIVER)
        stock = root / "f90" / "examples" / "xdfridr.f90"
        candidate = args.candidate.resolve()
        ref = root / "reference.exe"

        def run(*argv, data=b""):
            r = subprocess.run(argv, cwd=root, input=data, capture_output=True, timeout=90)
            assert r.returncode == 0 and not r.stderr, r
            return r.stdout.replace(bytes([13,10]), bytes([10]))

        def compile_ref(driver):
            run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, driver, "-o", ref)
            run(candidate, "--check", *files, driver)

        compile_ref(direct)
        want = run(ref)
        assert len(want.splitlines()) == 2 and run(candidate, *files, direct) == want
        compile_ref(stock)
        assert canonical(run(candidate, *files, stock)) == canonical(run(ref)) == (["input x,h"], [])
        data = bytes([10]).join((b"0.3 0.05", b"0.6 0.03", b""))
        expected = canonical(run(ref, data=data))
        assert expected[0] == ["input x,h", "DFRIDR=", "input x,h", "DFRIDR=", "input x,h"]
        assert len(expected[1]) == 2
        assert canonical(run(candidate, *files, stock, data=data)) == expected
        print("PASS: unchanged DFRIDR is exact; XDFRIDR EOF and two derivative/error rows match gfortran")


if __name__ == "__main__":
    main()
