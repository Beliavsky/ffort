"""Check reverse communication with initialized saved integer cells."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("protocol.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"protocol.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert len(a)==25 and a==b,(a,b)
    assert b[-15:]==[-1,1,2,1,1,2,-1,1,2,1,1,2,0,0,0],b
    for old,new in (
        ("exchange_request(n,state,i,j,cmp)","exchange_request(n,state,i,i,cmp)"),
        ("exchange_request(n,state,i,j,cmp)","exchange_request(n,state,i,(j),cmp)"),
        ("exchange_request(n,state,i,j,cmp)","exchange_request(n,state,i,j,state)"),
        ("next_index=next_index+1","cmp=5\n    next_index=next_index+1"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
