"""Check scoped finite-to-assumed-size numeric forwarding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("relay.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"relay.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==[1,2,3,4,5,38,7,8,9,10,11,12,31,32,33]
    for old,new,message in (
        ("call leaf(ld,a,x)", "call leaf(ld,(a),x)", ""),
        ("a(2,2)=a(2,2)+x(2)", "a(2,4)=a(2,2)+x(2)", "out of bounds"),
        ("a(2,2)=a(2,2)+x(2)", "a(2,2)=a(2,2)+x(4)", "out of bounds"),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
