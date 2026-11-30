"""Standalone consumers can bind explicit LU-style workspace interfaces."""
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
    assert f.stdout.split()==["1.00","5.00","4.00","1.00","6.00","5.00","4.00"],f

    for before,after in (
        ("real :: a(n,n), b(n), sign_det","real, target :: a(n,n), b(n), sign_det"),
        ("call apply(a,p,b)","call apply(a,p,b(:))"),
        ("call factor(a,p,sign_det)","call factor(a,p,b(1))"),
    ):
        p.write_text(source.replace(before,after),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
