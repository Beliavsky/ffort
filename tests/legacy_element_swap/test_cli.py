"""Check separately frozen writable cells from an explicit-shape array."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("pair.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"pair.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==b==[1,10,50,30,40,20,99],(a,b)
    for old,new,message in (
        ("right=n+1","right=left+1","overlapping actual arguments"),
        ("right=n+1","right=n+2","out of bounds"),
        ("swap(a(left),a(right-1))","swap((a(left)),a(right-1))",""),
        ("swap(a(left),a(right-1))","swap(a(left)+1d0,a(right-1))",""),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
