"""Check paired sorting by forwarded read-only vectors and writable cells."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("paired.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"paired.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==b,(a,b)
    for old,new,message in (
        ("exchange_cells(x(i),x(j))","exchange_cells(x(i),x(i))","overlapping actual arguments"),
        ("exchange_cells(x(i),x(j))","exchange_cells(x(i),x(n+1))","out of bounds"),
        ("exchange_cells(x(i),x(j))","exchange_cells((x(i)),x(j))",""),
        ("    cmp=0\n    if(x(i)<x(j))", "    x(i)=99d0\n    cmp=0\n    if(x(i)<x(j))", ""),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
