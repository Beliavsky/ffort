"""Check complete copyback through an omitted-INTENT rank-two dummy."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
args=p.parse_args()
ffort=args.candidate.resolve()
gnu=args.gnu.resolve()
source=Path(__file__).with_name("case.f90").read_text()
post=[-.8,0,0,-.6,0,1,0,0,0,0,1,0,.6,0,0,-.8]
pre=[.8,0,0,-.6,0,1,0,0,0,0,1,0,.6,0,0,.8]
eye=[float(i==j) for j in range(4) for i in range(4)]
reflection=[v/9 for v in [7,-4,-4,-4,1,-8,-4,-8,1]]
expected=post+[0,5]+pre+[0,5]+eye+[-6]*4+reflection+[1,2,2]

def run(argv,d):
    return subprocess.run(argv,cwd=d,capture_output=True,text=True,timeout=45)

def verify(res):
    assert res.returncode==0, (res.stdout,res.stderr)
    vals=list(map(float,res.stdout.split()))
    assert len(vals)==len(expected) and all(abs(v-e)<1e-12 for v,e in zip(vals,expected)), vals

with tempfile.TemporaryDirectory() as root:
    d=Path(root)
    f=d/"case.f90"
    exe=d/"native"
    f.write_text(source)
    r=run([gnu,"-std=f2018","-fcheck=all",f,"-o",exe],d)
    assert r.returncode==0,r.stderr
    verify(run([exe],d))
    r=run([ffort,"--check",f],d)
    assert r.returncode==0,r.stderr
    verify(run([ffort,f],d))
    f.write_text(source.replace("    h=-123d0\n",""))
    verify(run([ffort,f],d))
    nested="    call seed_square(n,g)"
    principal="call make_post(n,a,row,col,g)"
    for name,variant in [
        ("nested grouped",source.replace(nested,"    call seed_square(n,(g))")),
        ("nested computed",source.replace(nested,"    call seed_square(n,g+0d0)")),
        ("main grouped",source.replace(principal,"call make_post(n,a,row,col,(g))")),
        ("main computed",source.replace(principal,"call make_post(n,a,row,col,g+0d0)")),
        ("overlap",source.replace(principal,"call make_post(n,a,row,col,a)")),
        ("reflection grouped",source.replace("call seed_square(n,h)","call seed_square(n,(h))")),
        ("writes reflector",source.replace("call seed_square(n,h)","call seed_square(n,h)\n    v(1)=99d0")),
        ("writes row",source.replace(nested,nested+"\n    row=1")),
        ("writes input matrix",source.replace(nested,nested+"\n    a(row,col)=99d0")),
    ]:
        f.write_text(variant)
        r=run([ffort,"--check",f],d)
        assert r.returncode==1 and r.stderr and "Backtrace" not in r.stderr,(name,r.returncode,r.stdout,r.stderr)
print("PASS full square forwarding, trailing storage, and nondefinable/aliased arguments")
