"""Numerical and negative tests for scoped automatic-work-array calls."""
import argparse
from math import sqrt
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",type=Path,required=True)
p.add_argument("--gnu",type=Path,required=True)
args=p.parse_args()
ffort=args.candidate.resolve()
gnu=args.gnu.resolve()
source=Path(__file__).with_name("case.f90").read_text()
expected=[9,-5,0,0,9,3,4,0,0,2/sqrt(5),1/sqrt(5),0,-7,-7]+[0,0,0,0,-7,-7]*2

def run(argv,d):
    return subprocess.run(argv,cwd=d,capture_output=True,text=True,timeout=45)

def verify(r):
    assert r.returncode==0,(r.stdout,r.stderr)
    values=list(map(float,r.stdout.split()))
    assert len(expected)==len(values) and all(abs(v-e)<1e-12 for v,e in zip(values,expected)),values

with tempfile.TemporaryDirectory() as root:
    d=Path(root)
    f=d/"test.f90"
    exe=d/"native"
    f.write_text(source)
    r=run([gnu,"-std=f2018","-fcheck=all",f,"-o",exe],d)
    assert r.returncode==0,r.stderr
    verify(run([exe],d))
    r=run([ffort,"--check",f],d)
    assert r.returncode==0,r.stderr
    verify(run([ffort,f],d))
    call="call normalize_work(n,from_row,col,unit)"
    for label,variant in [
        ("parenthesized output",source.replace(call,"call normalize_work(n,from_row,col,(unit))")),
        ("computed output",source.replace(call,"call normalize_work(n,from_row,col,unit+0d0)")),
        ("different work extent",source.replace("unit(n)","unit(n+1)")),
        ("overlapping workspace",source.replace(call,"call normalize_work(n,from_row,col,from_row)")),
        ("output matrix expression",source.replace("call build_reflection(n,unit,h)","call build_reflection(n,unit,(h))")),
        ("writes readonly input",source.replace("    vecout(1:n)=0d0","    x(1)=99d0\n    vecout(1:n)=0d0")),
        ("writes readonly index",source.replace("    vecout(1:n)=0d0","    k=2\n    vecout(1:n)=0d0")),
    ]:
        f.write_text(variant)
        r=run([ffort,"--check",f],d)
        assert r.returncode==1 and r.stderr and "Backtrace" not in r.stderr,(label,r.stdout,r.stderr)
print("PASS automatic work arrays, vector section copyback, and expression/alias rejection")
