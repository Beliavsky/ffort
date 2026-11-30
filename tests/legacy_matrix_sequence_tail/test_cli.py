"""Writable matrix sequence association from a scalar element."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True,type=lambda s:Path(s).resolve())
p.add_argument("--gnu",required=True,type=lambda s:Path(s).resolve())
args=p.parse_args()
root=Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    ref=wd/"ref"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=35)

    expected={
        "nested.f90":"1 3 1 2 103 4 5 6",
        "cross_column.f90":"1 4 399 400 401 402 499 1500 501 502 2599 600 3601 602 699 700 701 702",
    }
    for name,values in expected.items():
        source=root/name
        g=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",source,"-o",ref)
        assert g.returncode==0,g
        native,f=run(ref),run(args.candidate,source)
        assert native.returncode==f.returncode==0,(native,f)
        assert native.stdout.split()==f.stdout.split()==values.split(),(native,f)
    print("PASS: nested copyback, both scalar outputs and a mid-column start with a different source stride")
    text=(root/"cross_column.f90").read_text()
    bad=wd/"bad.f90"
    bad.write_text(text.replace("a(0,5)","a(2,7)",1))
    f=run(args.candidate,bad)
    assert f.returncode!=0 and "fewer elements" in f.stderr and not f.stdout,f
    bad.write_text(text.replace(",l,r)",",l,l)",1))
    f=run(args.candidate,"--check",bad)
    assert f.returncode!=0,f
    print("PASS: insufficient backing and aliased scalar outputs rejected")
