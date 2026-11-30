"""Check writable seed + INTEGER and REAL vector forwarding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("permute.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "permute.f90"
    ref = Path(tmp) / "reference"
    for body, status in (
        (fixture, 0),
        (fixture.replace("state=20", "state=0").replace("state/=20", "state/=0"), 1),
        (fixture.replace("p=[3,2,1,5,4,-71]", "p=[3,2,1,5,5,-71]"), 1),
    ):
        source.write_text(body)
        comp = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(ref))
        assert comp.returncode == 0, comp
        g, f = run(str(ref)), run(args.candidate, str(source))
        assert g.returncode == f.returncode == status, (g, f)
        if status:
            assert g.stdout and g.stdout.split() == f.stdout.split(), (g, f)
        else:
            assert len(g.stdout.split()) == 19, g
            assert list(map(float, g.stdout.split())) == list(map(float, f.stdout.split())), (g, f)
    for old, new in (
        ("shuffle(5,x,state)", "shuffle(5,x,(state))"),
        ("draw(n,state,order)", "draw(n,state,(order))"),
        ("draw(n,state,order)", "draw(n,state+1,order)"),
        ("arrange(n,order,x)", "arrange(n,order,(x))"),
        ("pick(i,n,state)", "pick(i,n,(state))"),
        ("pick(i,n,state)", "pick(i,n,n)"),
        ("draw(n,state,order)", "draw(n+1,state,order)"),
        ("state=state+1", "lo=lo+1\n    state=state+1"),
    ):
        source.write_text(fixture.replace(old,new,1))
        comp = run(args.candidate, "--check", str(source))
        assert comp.returncode != 0 and not comp.stdout, (old, new, comp)

# Exercise the same checked permutation on fixed-width matrix columns.
validator = fixture[fixture.index("integer function missing"):fixture.index("subroutine arrange")]
matrix_body = fixture[fixture.index("subroutine arrange"):].replace(
    "real(8) :: x(n),held", "real(8) :: x(3,n),held(3)"
).replace("held=x(i)", "held(1:3)=x(1:3,i)").replace(
    "x(j)=x(k)", "x(1:3,j)=x(1:3,k)"
).replace("x(j)=held", "x(1:3,j)=held(1:3)")
driver = """program matrix
    implicit none
    integer :: order(6)
    real(8) :: x(3,6)
    order=[3,1,2,5,4,-71]
    x(1,:)=[1d0,2d0,3d0,4d0,5d0,99d0]
    x(2,:)=-x(1,:)
    x(3,:)=x(1,:)+10d0
    call arrange(5,order,x)
    write(*,'(6i4)') order
    write(*,'(3g14.6)') x
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "columns.f90"
    ref = Path(tmp) / "reference"
    body = validator + matrix_body + driver
    for program,status in [(body,0), (body.replace("3,1,2,5,4,-71", "3,1,2,5,5,-71"),1)]:
        source.write_text(program)
        comp = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(ref))
        assert comp.returncode == 0, comp
        g, f = run(str(ref)), run(args.candidate, str(source))
        assert g.returncode == f.returncode == status and g.stdout == f.stdout, (g,f)
        if status == 0:
            assert list(map(float,f.stdout.split())) == [
                3,1,2,5,4,-71,3,-3,13,1,-1,11,2,-2,12,5,-5,15,4,-4,14,99,-99,109
            ], f
    for old,new in [
        ("call arrange(5,order,x)", "call arrange(5,(order),x)"),
        ("call arrange(5,order,x)", "call arrange(5,order,(x))"),
        ("bad=missing", "n=2\n    bad=missing"),
    ]:
        source.write_text(body.replace(old,new))
        f=run(args.candidate, "--check", str(source))
        assert f.returncode != 0 and not f.stdout, (old,new,f)
