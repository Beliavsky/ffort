"""Check omitted INTENT inference through numeric calls and section copies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("apply.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"apply.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==[0,7,-54,-363,-5]
    for old,new,message in (
        ("call apply(4,3,a,weights,b,residual,info)", "call apply(4,3,a,weights,b,b,info)", ""),
        ("call apply(4,3,a,weights,b,residual,info)", "call apply(4,5,a,weights,b,residual,info)", "out of bounds"),
        ("residual(1:n)=b(1:n)", "residual(1:n)=b(1:n:2)", ""),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
