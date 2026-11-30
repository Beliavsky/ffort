"""Check private automatic REAL OUT staging through a named external interface."""
import argparse
from pathlib import Path
import tempfile
import subprocess

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = Path(__file__).with_name("relay.f90").read_text(encoding="ascii")
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp,"relay.f90")
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)
    path.write_text(source, encoding="ascii")
    built=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert built.returncode==0,built
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["2.0","4.0","6.0"],f
    section = (source.replace("real :: scratch(size(y))","integer :: n\n    real :: scratch(0:size(y)+1)")
               .replace("call fill(scratch)", "n=size(y)\n    scratch(0)=99.0\n    scratch(n+1)=88.0\n    call fill(scratch(1:n))")
               .replace("y=2.0*scratch", "if(scratch(0)/=99.0.or.scratch(n+1)/=88.0)error stop 1\n    y=2.0*scratch(1:n)"))
    path.write_text(section, encoding="ascii")
    built=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert built.returncode==0,built
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["2.0","4.0","6.0"],f
    for old,new,message in [
        ("call fill(scratch)","call fill(scratch(::2))","external call"),
        ("call fill(scratch)","call fill(y)","external call"),
        ("        x(j)=real(j)","        if(j/=1)x(j)=real(j)","uninitialized"),
    ]:
        path.write_text(source.replace(old,new,1),encoding="ascii")
        f=run(args.candidate,path)
        assert f.returncode!=0 and message in f.stderr.lower(),f
