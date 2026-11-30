"""Local callable USE ONLY coexists with independent host association."""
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
module series_tools
    implicit none
    private
    public :: make, apply, width
    integer, parameter :: width=3
    interface make
        module procedure private_series, private_scalar
    end interface
contains
    function private_series(base,n) result(values)
        integer, intent(in) :: base,n
        integer :: i,values(n)
        do i=1,n
            values(i)=base+i
        end do
    end function
    real function private_scalar(a)
        real,intent(in) :: a
        private_scalar=a+0.5
    end function
    subroutine apply(x)
        integer,intent(inout) :: x
        x=x+2
    end subroutine
end module
module clients
    use series_tools, only: width
    implicit none
contains
    subroutine own_import(result)
        use series_tools, only: make, apply
        integer,intent(out) :: result
        integer :: matrix(width,2)
        matrix=spread(make(0,width),2,2)
        result=sum(matrix)+int(make(2.0))
        call apply(result)
    end subroutine
    subroutine sibling(result)
        integer,intent(out) :: result
        result=width
    end subroutine
    subroutine zero_args
        if(width/=3)error stop 2
    end subroutine
end module
program example
    use clients, only: own_import, sibling, zero_args
    implicit none
    integer :: x,y
    call zero_args
    call own_import(x)
    call sibling(y)
    print '(2i4)',x,y
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    f, exe = Path(tmp)/"case.f90", Path(tmp)/"ref"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    f.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    g, r = run(exe), run(ff, f)
    assert g.returncode == r.returncode == 0 and g.stdout == r.stdout, (g, r)
    assert r.stdout.split() == ["16", "3"], r
    for bad in (
        source.replace("only: make, apply", "only: make, apply, private_scalar"),
        source.replace("result=width", "result=int(make(1.0))"),
        source.replace("integer :: matrix(width,2)", "integer :: matrix(width,2), apply"),
    ):
        f.write_text(bad)
        r = run(ff, "--check", f)
        assert r.returncode in (1, 2) and "Backtrace" not in r.stderr, r
print("PASS module procedure-local callable USE ONLY, private specifics and sibling scopes")
