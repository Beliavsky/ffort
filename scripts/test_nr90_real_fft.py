"""Test unchanged REALFT from a local NR90 ZIP; --candidate adds a parity run."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract


def program(kind, tol):
    return f"""
program real_fft
    use nrtype, only: {kind}
    use nr, only: realft
    implicit none
    integer, parameter :: n=32
    real({kind}), parameter :: tol={tol}_{kind}
    real({kind}) :: source(n), packed(n), work(n), fresh_inverse(n)
    complex({kind}) :: workspace(n/2)
    integer :: j
    do j=1,n
        source(j)=real(mod(j*j,11)-5,{kind})/4.0_{kind}
    end do
    packed=source
    call realft(packed,1)
    work=source
    ! Both supplied-workspace calls intentionally start with one undefined array.
    call realft(work,1,workspace)
    if (any(work/=source)) error stop 1
    if (any(abs(workspace-cmplx(packed(1:n-1:2),packed(2:n:2),kind={kind}))>tol)) error stop 2
    call realft(fresh_inverse,-1,workspace)
    call realft(packed,-1)
    if (any(abs(2.0_{kind}*packed/n-source)>tol)) error stop 3
    if (any(abs(2.0_{kind}*fresh_inverse/n-source)>tol)) error stop 4
    source=0.0_{kind}
    source(1)=2.0_{kind}
    call realft(source,1)
    if (any(abs(source(1:n-1:2)-2.0_{kind})>tol)) error stop 5
    if (abs(source(2)-2.0_{kind})>tol.or.any(abs(source(4:n:2))>tol)) error stop 6
    print '(i4)', n
end program
"""


CORREL_CONVLV = """
program fft_callers
    use nrtype, only: sp
    use nr, only: correl, convlv
    implicit none
    integer,parameter :: n=8
    real(sp),parameter :: tol=2.0e-6_sp
    real(sp) :: a(n), b(n), c(n), expected(n), saved_a(n), saved_b(n), kernel(3)
    integer :: i, lag
    a=[1.0_sp,2.0_sp,0.0_sp,0.0_sp,0.0_sp,0.0_sp,0.0_sp,0.0_sp]
    b=[0.0_sp,1.0_sp,3.0_sp,0.0_sp,0.0_sp,0.0_sp,0.0_sp,0.0_sp]
    saved_a=a
    saved_b=b
    do lag=0,n-1
        expected(lag+1)=0.0_sp
        do i=1,n
            expected(lag+1)=expected(lag+1)+a(mod(i-1+lag,n)+1)*b(i)
        end do
    end do
    c=correl(a,b)
    if(any(abs(c-expected)>tol)) error stop 11
    if(any(a/=saved_a).or.any(b/=saved_b)) error stop 12
    kernel=[2.0_sp,0.0_sp,0.0_sp]
    c=convlv(a,kernel,1)
    if(any(abs(c-2.0_sp*saved_a)>tol).or.any(a/=saved_a)) error stop 13
    a=c
    c=convlv(a,kernel,-1)
    if(any(abs(c-saved_a)>tol)) error stop 14
    print '(i4)',n
end program
"""


def corrected_caller_interface(original, output):
    """Copy just the stale INTENT declarations; leave the archive untouched."""
    data = original.read_bytes()
    for name, formals in ((b"correl", rb"data1,[ \t]*data2"), (b"convlv", rb"data")):
        block = re.compile(rb"(^[ \t]*FUNCTION[ \t]+"+name+rb"\([^\n]*\n)(.*?)(^[ \t]*END FUNCTION[ \t]+"+name+rb"\b)",
                           re.I | re.M | re.S)
        intent = re.compile(rb"\bINTENT\(IN\)([ \t]*::[ \t]*"+formals+rb"[ \t]*\r?$)", re.I | re.M)
        def patch(match):
            updated, total = intent.subn(rb"INTENT(INOUT)\1", match[2])
            assert total == 1, f"expected one stale declaration in {name!r}"
            return match[1]+updated+match[3]
        data, total = block.subn(patch, data)
        assert total == 1, f"expected one interface for {name!r}"
    output.write_bytes(data)
    return output


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", type=Path, help="also run the interpreter")
    cli.add_argument("--gnu", default="gfortran")
    cli.add_argument("--callers", action="store_true", help="also run unchanged CORREL and CONVLV")
    cli.add_argument("--repair-caller-interfaces", action="store_true",
                     help="for --callers only, correct stale INTENT declarations in a temporary nr.f90 copy")
    a = cli.parse_args()
    if a.repair_caller_interfaces and not a.callers:
        cli.error("--repair-caller-interfaces requires --callers")
    with tempfile.TemporaryDirectory(prefix="nr90-real-fft-") as tmp:
        wd = Path(tmp)
        extract(a.archive.resolve(), wd)
        recipes = wd/"f90/recipes"
        base = [recipes/(name+".f90") for name in ("nrtype", "nrutil", "nr", "four1", "fourrow", "realft")]

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=80)

        for kind in ("sp", "dp"):
            # REALFT_DP intentionally uses single-precision twiddles in the
            # original; the reference tolerance is not double epsilon.
            probe, exe = wd/f"check_{kind}.f90", wd/"ref.exe"
            probe.write_text(program(kind, "2.0e-6"), encoding="ascii")
            sources = base+[probe]
            g = run(a.gnu, "-std=legacy", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, "-o", exe)
            assert g.returncode == 0, g
            g = run(exe)
            assert g.returncode == 0 and g.stdout.split() == ["32"], g
            if a.candidate:
                f = run(a.candidate.resolve(), *sources)
                assert f.returncode == 0 and f.stdout == g.stdout, f
            print(f"PASS {kind.upper()} REALFT impulse, packed/workspace agreement, and both inverse paths"
                  f" ({'GNU and FortFront' if a.candidate else 'GNU reference only'})")
        if a.candidate:
            # Test negative cases on this independent driver only. Never edit
            # the archived prototypes, examples or numerical routines.
            probe = wd/"check_guards.f90"
            source = program("sp", "2.0e-6")
            for actual in ("workspace(::2)", "(workspace)"):
                probe.write_text(source.replace("realft(work,1,workspace)", f"realft(work,1,{actual})"), encoding="ascii")
                f = run(a.candidate.resolve(), "--check", *base, probe)
                assert f.returncode in (1, 2) and "Backtrace" not in f.stderr, f
            probe.write_text(source.replace("call realft(packed,1)", "call realft(fresh_inverse,-1,workspace)"), encoding="ascii")
            f = run(a.candidate.resolve(), *base, probe)
            assert f.returncode == 2 and "uninitialized" in f.stderr.lower() and "Backtrace" not in f.stderr, f
            print("PASS REALFT rejects unsupported workspace actuals and reads of undefined inverse input")
        if a.callers:
            probe, exe = wd/"check_callers.f90", wd/"ref-callers.exe"
            probe.write_text(CORREL_CONVLV, encoding="ascii")
            caller_base = base.copy()
            if a.repair_caller_interfaces:
                caller_base[2] = corrected_caller_interface(base[2], wd/"nr_repaired_intents.f90")
            sources = caller_base + [recipes/(name+".f90") for name in ("correl", "convlv")] + [probe]
            g = run(a.gnu, "-std=legacy", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, "-o", exe)
            assert g.returncode == 0, g
            g = run(exe)
            assert g.returncode == 0 and g.stdout.split() == ["8"], g
            if a.candidate:
                f = run(a.candidate.resolve(), *sources)
                assert f.returncode == 0 and f.stdout == g.stdout, f
            mode = "temporary interface correction" if a.repair_caller_interfaces else "original interfaces"
            print(f"PASS CORREL against direct wrapped sum; CONVLV convolution and deconvolution [{mode}]"
                  f" ({'GNU and FortFront' if a.candidate else 'GNU reference only'})")



if __name__ == "__main__":
    main()
