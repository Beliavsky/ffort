"""A read-only scalar dummy receives a checked value, not a pointer descriptor."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source=Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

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
    assert f.stdout.split()==["4.00","6.00"],f

    for before,after,match in (
        ("points(i)","points(i+2)","out of bounds"),
        ("    points(1)=2.0\n","","uninitialized"),
        ("real, intent(in) :: x","real, intent(inout) :: x","intent(in)"),
    ):
        p.write_text(source.replace(before,after),encoding="ascii")
        f=run(args.candidate,p)
        assert f.returncode!=0 and not f.stdout and match in f.stderr.lower(),f

    writable=source.replace("    real function twice(x)",
                            "    subroutine overwrite(x)\n        real, intent(out) :: x\n        x=0.0\n    end subroutine\n    real function twice(x)")
    writable=writable.replace("    call configure()","    call configure()\n    call overwrite(points(1))")
    p.write_text(writable,encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout and "pointer actual" in f.stderr.lower(),f
