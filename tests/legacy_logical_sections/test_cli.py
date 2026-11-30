"""Ordered read-only REAL sections in a caller-typed external LOGICAL function."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True,type=lambda s:Path(s).resolve())
p.add_argument("--gnu",required=True,type=lambda s:Path(s).resolve())
args=p.parse_args()
src=Path(__file__).with_name("compare.f90").resolve()

with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    ref=wd/"ref"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=35)

    g=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",src,"-o",ref)
    assert g.returncode==0,g
    native,f=run(ref),run(args.candidate,src)
    assert native.returncode==f.returncode==0,(native,f)
    assert native.stdout.split()==f.stdout.split()==["T","F","F","F","F","T"],(native,f)
    print("PASS: column sections, reverse order, empty prefix and caller-local LOGICAL binding")
    bad=wd/"bad.f90"
    bad.write_text(src.read_text().replace("greater(3,a(0:2,4)","greater(4,a(0:2,4)",1))
    f=run(args.candidate,bad)
    assert f.returncode!=0 and "fewer elements" in f.stderr,f
    bad.write_text(src.read_text().replace("    greater=.false.","    a(1)=9d0\n    greater=.false.",1))
    f=run(args.candidate,"--check",bad)
    assert f.returncode!=0,f
    print("PASS: short section and writes to readonly function dummies rejected")
