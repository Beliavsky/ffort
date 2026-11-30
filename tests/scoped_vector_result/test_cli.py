"""A scoped array-valued interface can supply arithmetic for a matrix column."""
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
    assert f.stdout.split()==["4.25","-1.00","1.00","6.25","2.00","3.00"],f

    for before,after in (
        ("(residual(x)-v)", "(residual(v)-v)"),
        ("    residual(1)=", "    print *, 99\n    residual(1)="),
        ("real :: residual(size(x))","real :: residual(size(x)+1)"),
        ("\nfunction residual(x)", "\nfunction other(x)"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
