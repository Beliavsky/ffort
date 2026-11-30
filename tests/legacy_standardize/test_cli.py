"""Check read-only vector calls with a writable real scalar result."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("standardize.f90").read_text()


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
    assert len(a)==len(b)==15 and all(math.isclose(x,y,abs_tol=1e-14) for x,y in zip(a,b)),(a,b)
    for old,new in (
        ("avg(n,a,mu)","avg(n,a,(mu))"),
        ("avg(n,a,mu)","avg(n,z,mu)"),
        ("avg(n,a,mu)","avg(n+1,a,mu)"),
        ("mu=sum(x(1:n))","x(1)=20d0\n    mu=sum(x(1:n))"),
        ("center(4,a,z)","center(4,a,a)"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
