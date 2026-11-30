"""A caller can import an explicit finite-difference matrix workspace interface."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
original=Path(__file__).resolve().parent.parent.joinpath("scoped_vector_result","witness.f90").read_text(encoding="ascii")
source=original.replace("program witness","subroutine runner()",1)
source=source.replace("real :: x(2), y(2), jac(2,2)","real :: x(2), jac(2,2)\n    real, target :: y(2)")
source=source.replace("end program","end subroutine\n\nprogram witness\n    implicit none\n    call runner()\nend program",1)

with tempfile.TemporaryDirectory() as cwd:
    p=Path(cwd,"witness.f90")

    def run(*argv):
        return subprocess.run(argv,cwd=cwd,capture_output=True,text=True,timeout=30)

    p.write_text(source,encoding="ascii")
    built=run(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
    assert built.returncode==0,built
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)

    for before,after in (
        ("call probe(x,y,jac)","call probe(x,x,jac)"),
        ("call probe(x,y,jac)","call probe(x,y,jac(:,:))"),
        ("real :: x(2), jac(2,2)","real, target :: x(2), jac(2,2)"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
