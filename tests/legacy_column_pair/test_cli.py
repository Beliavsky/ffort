"""Check column-window size, bounds, and overlap for sequence association."""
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
    assert a==b,(a,b)
    assert a==[9,10,11,4,5,6,7,8,1,2,3,12]
    src.write_text(fixture.replace("call swap_prefix(3,4,3,a,1,3)",
        "call exchange_strided(3,a(1,1),1,a(1,3),1)"))
    f=run(args.candidate,str(src))
    assert f.returncode==0 and not f.stderr and list(map(float,f.stdout.split()))==a,f
    for old,new,message in (
        ("swap_prefix(3,4,3,a,1,3)", "swap_prefix(3,4,3,a,1,1)", "overlapping actual arguments"),
        ("swap_prefix(3,4,3,a,1,3)", "swap_prefix(5,4,3,a,1,2)", "exceeds"),
        ("swap_prefix(3,4,3,a,1,3)", "swap_prefix(3,4,3,a,1,4)", "out of bounds"),
        ("exchange_strided(n,a(1,j),1,a(1,k),1)", "exchange_strided(n,a(1,j),2,a(1,k),1)", ""),
        ("exchange_strided(n,a(1,j),1,a(1,k),1)", "exchange_strided(n,(a(1,j)),1,a(1,k),1)", ""),
    ):
        assert fixture.count(old)==1
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
