"""Readonly nested matrix forwarding preserves a distinct physical leading extent."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True,type=lambda s:Path(s).resolve())
p.add_argument("--gnu",required=True,type=lambda s:Path(s).resolve())
args=p.parse_args()
src=Path(__file__).with_name("report.f90").resolve()

with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    ref=wd/"ref"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=35)
    g=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",src,"-o",ref)
    assert g.returncode==0,g
    native,f=run(ref),run(args.candidate,src)
    assert native.returncode==f.returncode==0,(native,f)
    assert native.stdout.split()==f.stdout.split()=="padded 1 2 4 5 7 8 empty -4".split(),(native,f)
    print("PASS: forwarded REAL matrix preserves physical stride and distinct active row count")
    bad=wd/"bad.f90"
    for old,new in [
        ("call show(lda,m,n,a,title)","call show(m,m,n,a,title)"),
        ("    print *,trim(title)","    a(1,1)=0d0\n    print *,trim(title)"),
    ]:
        bad.write_text(src.read_text().replace(old,new,1))
        f=run(args.candidate,"--check",bad)
        assert f.returncode!=0,f
    print("PASS: altered leading extent and writes to readonly backing are rejected")
