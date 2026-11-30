"""Check independent readonly source, local index workspace, and output vectors."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("unique.f90").read_text()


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
    a,b=(list(map(int,x.stdout.split())) for x in (g,f))
    assert a==b==[2,4,1,-77,-77,-77,3,1,1,2,3,-88],(a,b)
    for old,new in (
        ("sort_indices(n,x,work)","sort_indices(n,x,(work))"),
        ("sort_indices(n,x,work)","sort_indices(m,x,work)"),
        ("sort_indices(n,x,work)","sort_indices(n,x,groups)"),
        ("p(i)=i","x(i)=0d0\n        p(i)=i"),
        ("3,0.05d0,reps,groups","3,0.05d0,reps,reps"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src))
        assert f.returncode!=0,(old,new,f)
