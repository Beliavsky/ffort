"""Check read-only column inputs to ordinary numerical functions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("columns.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"columns.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==[-600,5,18,600,5,18]
    for old,new,message in (
        ("reductions(2,4,2,a,2,2,r,d)", "reductions(4,4,2,a,2,2,r,d)", "exceeds"),
        ("reductions(2,4,2,a,2,2,r,d)", "reductions(2,4,2,a,2,3,r,d)", "out of bounds"),
        ("norm_window(n,a(offset,col),1)", "norm_window(n,a(offset,col),2)", ""),
        ("norm_window(n,a(offset,col),1)", "norm_window(n,(a(offset,col)),1)", ""),
        ("s=0d0", "x(1)=3d0\n        s=0d0", ""),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
