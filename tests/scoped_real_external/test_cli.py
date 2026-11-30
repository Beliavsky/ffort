"""Caller-local REAL(8) function declaration with a saved coefficient table."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True,type=lambda p:Path(p).resolve())
parser.add_argument("--gnu",required=True,type=lambda p:Path(p).resolve())
args=parser.parse_args()
source=Path(__file__).with_name("call.f90").resolve()

with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    native=wd/"native"

    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=40)

    build=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",source,"-o",native)
    assert build.returncode==0,build
    gn,ff=run(native),run(args.candidate,source)
    assert gn.returncode==ff.returncode==0,(gn,ff)
    assert gn.stdout.split()==ff.stdout.split()==["36","96"],(gn,ff)
    print("PASS: nested external REAL(8) calls read a saved coefficient table")

    bad=wd/"bad.f90"
    for old,new in [
        ("x, series","x\n    real :: series"),
        ("series(abs(x))+series(abs(x))","series(1.0)+series(x)"),
        ("    y=0d0","    x=1d0\n    y=0d0"),
    ]:
        bad.write_text(source.read_text().replace(old,new,1))
        ff=run(args.candidate,"--check",bad)
        assert ff.returncode!=0,(new,ff)
    print("PASS: incompatible result kind, argument kind and writable nested dummy rejected")
