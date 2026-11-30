"""Check spaced ELSE WHERE, masked arms, and selected-element copyback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("step.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"test.f90"
    exe=Path(tmp)/"reference"
    for body in (fixture, fixture.replace("else where", "elsewhere")):
        src.write_text(body)
        g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
        assert g.returncode==0,g
        g,f=run(str(exe)),run(args.candidate,str(src))
        assert g.returncode==f.returncode==0,(g,f)
        a,b=(list(map(float,x.stdout.split())) for x in (g,f))
        assert a==b==[1,1,1,2,3,3,-77,1,1,1,-77,-77,-77,-77],(a,b)
    for old,new in (
        ("y=2d0","x=2d0"),
        ("classify(3d0,6,x,y)","classify(3d0,6,x,(y))"),
        ("classify(3d0,6,x,y)","classify(3d0,6,x,x)"),
        ("else where(x==t)","else where"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
