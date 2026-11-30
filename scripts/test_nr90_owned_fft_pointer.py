"""Verify frame-owned complex pointers as value actuals to unchanged FOUR1."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def outer(kind, tol):
    return f"""
subroutine probe_{kind}(n,total)
    use nrtype, only: {kind}
    use nr, only: four1
    implicit none
    integer,intent(in)::n
    integer,intent(out)::total
    complex({kind}),pointer :: work(:)
    complex({kind}) :: expected
    allocate(work(n))
    work=cmplx(0.0_{kind},0.0_{kind},kind={kind})
    expected=cmplx(2.0_{kind},-1.0_{kind},kind={kind})
    work(1)=expected
    call four1(work,1)
    if(any(abs(work-expected)>{tol}_{kind}))error stop 1
    call four1(work,-1)
    if(abs(work(1)/n-expected)>{tol}_{kind})error stop 2
    if(any(abs(work(2:n)/n)>{tol}_{kind}))error stop 3
    total=int(real(work(1)/n))
    deallocate(work)
end subroutine
"""


API = """
module probe_api
    implicit none
    interface
        subroutine probe_sp(n,total)
            integer,intent(in)::n
            integer,intent(out)::total
        end subroutine
    end interface
    interface
        subroutine probe_dp(n,total)
            integer,intent(in)::n
            integer,intent(out)::total
        end subroutine
    end interface
end module
"""

MAIN = """
program checked_fft
    use probe_api
    implicit none
    integer::total
    call probe_sp(32,total)
    print '(i3)',total
    call probe_dp(32,total)
    print '(i3)',total
end program
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", type=Path, required=True)
    cli.add_argument("--gnu", default="gfortran")
    a = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-pointer-fft-") as tmp:
        wd = Path(tmp)
        extract(a.archive.resolve(), wd)
        recipes = wd/"f90/recipes"
        base = [recipes/(x+".f90") for x in ("nrtype","nrutil","nr","four1","fourrow")]
        text = outer("sp", "2.0e-5") + outer("dp", "1.0e-12")
        wrapper, main, exe = wd/"probe.f90",wd/"main.f90",wd/"ref.exe"
        api = wd/"api.f90"
        api.write_text(API, encoding="ascii")
        base.append(api)
        wrapper.write_text(text, encoding="ascii")
        main.write_text(MAIN, encoding="ascii")

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=75)

        built = run(a.gnu, "-std=legacy", "-fcheck=all", *base, wrapper, main, "-o", exe)
        assert built.returncode == 0, built
        g, f = run(exe), run(a.candidate.resolve(), *base, wrapper, main)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout.split() == ["2","2"], f
        for wrong in ("work(::2)", "(work)"):
            wrapper.write_text(text.replace("four1(work,1)", f"four1({wrong},1)"), encoding="ascii")
            bad = run(a.candidate.resolve(), "--check", *base, wrapper, main)
            assert bad.returncode in (1, 2) and "Backtrace" not in bad.stderr, bad
        # INOUT must not receive an undefined backing cell.
        wrapper.write_text(text.replace("    work=cmplx(0.0_", "    work(1)=cmplx(0.0_"), encoding="ascii")
        bad = run(a.candidate.resolve(), *base, wrapper, main)
        assert bad.returncode == 2 and "uninitialized" in bad.stderr.lower() and "Backtrace" not in bad.stderr, bad
        print("PASS unchanged FOUR1 SP/DP with private complex pointer storage, and unsafe actual guards")


if __name__ == "__main__":
    main()
