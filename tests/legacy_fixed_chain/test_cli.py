"""Check fixed-size nested vector outputs and frozen ownership."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("chain.f90").read_text()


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
    assert a==b==[1,2,3,97,4,5,6,98,7,8,9,99,41,89,112,-77],(a,b)
    for old,new in (
        ("compose(a,b,c,w)","compose(a,b,c,(w))"),
        ("compose(a,b,c,w)","compose(a,b,c,a)"),
        ("combine(b,c,q)","combine(b,c,b)"),
        ("combine(a,q,w)","combine(a,b,w)"),
        ("combine(b,c,q)","combine(q,c,q)"),
        ("w(3)=a(3)*b(1)+a(1)","w(2)=a(3)*b(1)+a(1)"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
