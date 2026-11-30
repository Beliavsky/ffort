"""A writable explicit vector prefix and a separate readonly integer selector."""
import argparse
from pathlib import Path
import subprocess
import tempfile
p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
src=Path(__file__).with_name("reference.f90").read_text()
with tempfile.TemporaryDirectory() as td:
    def run(*argv):
        return subprocess.run(argv,cwd=td,text=True,capture_output=True,timeout=60)
    p=Path(td,"test.f90")
    p.write_text(src)
    g=run(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert list(map(float,f.stdout.split()))==[0,1,0,41,41]+[0,0,0,41,41]*3+[2],f
    for old,new in [
        ("call seed_row(3,i,x)","call seed_row(3,i,(x))"),
        ("  a(1:n)=0d0","  i=1\n  a(1:n)=0d0"),
    ]:
        p.write_text(src.replace(old,new,1))
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0,(old,new,f)
