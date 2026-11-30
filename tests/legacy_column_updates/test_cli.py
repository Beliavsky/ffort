"""Check scaled writable column windows and read-only update inputs."""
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
    assert a==[17,2,4,18,19,9,18,20]
    for old,new,message in (
        ("update(2,4,2,a,2,1,2)", "update(2,4,2,a,2,1,1)", "overlapping actual arguments"),
        ("update(2,4,2,a,2,1,2)", "update(4,4,2,a,2,1,2)", "exceeds"),
        ("scale_vec(n,2d0,a(r,j),1)", "scale_vec(n,2d0,a(r,j),2)", ""),
        ("scale_vec(n,2d0,a(r,j),1)", "scale_vec(n,2d0,(a(r,j)),1)", ""),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
