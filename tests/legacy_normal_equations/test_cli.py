"""Verify checked module forwarding to typed square and mixed external CALLs."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source=Path(__file__).with_name("normal.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"normal.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["0","4.00","24.00"],f
    # Verify scalar forwarding independently of an earlier direct flag store.
    flag_source=source.replace(" c=a\n flag=0", " c=a\n flag=7",1)
    flag_source=flag_source.replace(" flag=0\n if(m<n)", " if(m<n)",1)
    flag_source=flag_source.replace(" call solve_local(3,2,a,b,x,flag)", " x=41d0\n call solve_local(3,2,a,b,x,flag)")
    path.write_text(flag_source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["7","41.00","41.00"],f
    for old,new in [
        ("call scale(n,ata,fac,flag)", "call scale(n,ata,ata,flag)"),
        ("call scale(n,ata,fac,flag)", "call scale(m,ata,fac,flag)"),
        ("call solve_local(3,2,a,b,x,flag)", "call solve_local(3,2,a,b,b,flag)"),
        ("call solve_local(3,2,a,b,x,flag)", "call solve_local(3,2,a,b,x,(flag))"),
        ("atb(1:n)=matmul(transpose(a(1:m,1:n)),b(1:m))", "b(1)=0d0\n atb(1:n)=matmul(transpose(a(1:m,1:n)),b(1:m))"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=(run(args.candidate,path) if "a,b,b,flag" in new else run(args.candidate,"--check",path))
        assert f.returncode!=0,(old,new,f)
