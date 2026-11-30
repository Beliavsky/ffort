"""Closed same-sized vector results can be built by assigning individual cells."""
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
    assert f.stdout.split()==["7.00","7.00"],f

    for text,word in (
        (source.replace("x(2), y(2)","x(3), y(3)").replace("[2.0,3.0]","[2.0,3.0,4.0]"),"uninitialized"),
        (source.replace("x(2), y(2)","x(1), y(1)").replace("[2.0,3.0]","[2.0]"),"out of bounds"),
        (source.replace("    residual(1)=","    print *, 99\n    residual(1)="),"interface"),
    ):
        p.write_text(text,encoding="ascii")
        f=run(args.candidate,p)
        assert f.returncode!=0 and not f.stdout and word in f.stderr.lower(),f
