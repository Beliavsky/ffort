"""Check two writable column windows and readonly rotation scalars."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("rotation.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"rotation.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==[1,10,11,4,5,6,7,8,9,-2,-3,12]
    for old,new,message in (
        ("rotate(2,4,3,a,1,3)", "rotate(2,4,3,a,1,1)", "overlapping actual arguments"),
        ("rotate(2,4,3,a,1,3)", "rotate(4,4,3,a,1,3)", "exceeds"),
        ("drot(n,a(2,j),1,a(2,k),1", "drot(n,a(2,j),2,a(2,k),1", ""),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
