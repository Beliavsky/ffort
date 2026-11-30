"""Check a readonly vector forwarded from one scalar reducer to another."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("circular.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"test.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert len(a)==len(b)==3 and all(math.isclose(x,y,abs_tol=1e-14) for x,y in zip(a,b)),(a,b)
    for old,new in (
        ("average(n,x,center)","average(n,x,(center))"),
        ("average(n,x,center)","average(n+1,x,center)"),
        ("average(n,x,center)","average(n,x,r)"),
        ("r=sum(x(1:n))","x(1)=7d0\n    r=sum(x(1:n))"),
        ("average(n,x,center)","dispersion(n,x,center)"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
