"""Read a fixed matrix dummy in a nested call without writable association."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",type=Path,required=True)
p.add_argument("--gnu",type=Path,required=True)
args=p.parse_args()
fpm=args.candidate.resolve()
gnu=args.gnu.resolve()
source=Path(__file__).with_name("case.f90").read_text()
expected=[10,.6,-.2,-.7,.4,1,0,0,1,4,2,7,6,0,0,0,0,0]

def run(argv,d):
    return subprocess.run(argv,cwd=d,capture_output=True,text=True,timeout=45)

def verify(r):
    assert r.returncode==0,(r.stdout,r.stderr)
    t=list(map(float,r.stdout.split()))
    assert len(t)==len(expected) and all(abs(v-e)<1e-12 for v,e in zip(t,expected)),t

with tempfile.TemporaryDirectory() as root:
    d=Path(root)
    f=d/"case.f90"
    f.write_text(source)
    exe=d/"native"
    r=run([gnu,"-std=f2018","-fcheck=all",f,"-o",exe],d)
    assert r.returncode==0,r.stderr
    verify(run([exe],d))
    r=run([fpm,"--check",f],d)
    assert r.returncode==0,r.stderr
    verify(run([fpm,f],d))
    for label,variant in [
        ("matrix expression",source.replace("call inverse(a,b,d)","call inverse(a,(b),d)")),
        ("scalar expression",source.replace("call inverse(a,b,d)","call inverse(a,b,d+0d0)")),
        ("matrix overlap",source.replace("call inverse(a,b,d)","call inverse(a,a,d)")),
        ("writes input",source.replace("    d=signed_area(a)","    a(1,1)=5d0\n    d=signed_area(a)")),
        ("forwards writable",source.replace("d=signed_area(a)","d=signed_area(b)")),
    ]:
        f.write_text(variant)
        r=run([fpm,"--check",f],d)
        assert r.returncode==1 and r.stderr and "Backtrace" not in r.stderr,(label,r.stdout,r.stderr)
print("PASS scoped fixed-matrix inverse; singular fill and nondefinable/aliased output rejection")
