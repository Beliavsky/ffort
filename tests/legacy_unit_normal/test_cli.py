"""Check whole-vector plus seed forwarding through two legacy callees."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("unit.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"test.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert len(a)==len(b)==12 and all(math.isclose(x,y,abs_tol=1e-14) for x,y in zip(a,b)),(a,b)
    for old,new in (
        ("transformed(n,seed,x)","transformed(n,(seed),x)"),
        ("transformed(n,seed,x)","transformed(n,seed,(x))"),
        ("transformed(n,seed,x)","transformed(n+1,seed,x)"),
        ("transformed(n,seed,x)","transformed(n,n,x)"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)

matrix = """program test_matrix
    implicit none
    integer :: seed
    real(8) :: x(2,3)
    x=-91d0
    seed=10
    call matrix_values(2,0,seed,x)
    if(seed/=10.or.any(x/=-91d0)) stop 3
    call matrix_values(2,2,seed,x)
    if(seed/=14.or.any(x(:,3)/=-91d0)) stop 1
    write(*,'(i8)') seed
    write(*,'(2f16.8)') x
end program

subroutine matrix_values(m,n,seed,x)
    implicit none
    integer :: m,n,seed
    real(8) :: x(m,n)
    call transformed(m*n,seed,x)
end subroutine

""" + fixture[fixture.index("subroutine transformed(n,seed,x)"):]
with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"matrix.f90"
    exe=Path(tmp)/"reference"
    src.write_text(matrix)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    for new in (
        "transformed(m*n,seed,(x))",
        "transformed(m*n,(seed),x)",
        "transformed(m*n,m,x)",
        "transformed(m*m,seed,x)",
        "transformed(m*n+1,seed,x)",
    ):
        src.write_text(matrix.replace("transformed(m*n,seed,x)",new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0 and not f.stdout,(new,f)
