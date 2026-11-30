"""Independent quadrature call handles and definedness-preserving writeback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate",type=Path,required=True)
p.add_argument("--gnu",type=Path,required=True)
a=p.parse_args()
ff,gnu=a.candidate.resolve(),a.gnu.resolve()
root=Path(__file__).parent
small=(root/"nested_real_callback.f90").read_text()
staged=(root/"nested_staged_relay.f90").read_text()
bad_read=(root/"nested_staged_relay_undefined.f90").read_text()

with tempfile.TemporaryDirectory() as d:
    tmp=Path(d)
    src,exe=tmp/"relay.f90",tmp/"gnu"

    def run(*args):
        return subprocess.run(args,cwd=tmp,capture_output=True,text=True,timeout=45)

    for text,expected in ((small,[28.0]),(staged,[51227,122965,51754,124230,51227])):
        src.write_text(text)
        b=run(gnu,"-std=f2018","-O0","-fcheck=all","-finit-real=snan","-ffpe-trap=invalid",src,"-o",exe)
        assert b.returncode==0,b
        g,f=run(exe),run(ff,src)
        assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
        assert [float(x) for x in f.stdout.splitlines()]==expected,f

    src.write_text(bad_read)
    r=run(ff,src)
    assert r.returncode==2 and not r.stdout and "read of uninitialized variable answer" in r.stderr,r

    for text in (
        small.replace("    answer=0.5", "    print *, 'unexpected effect'\n    answer=0.5"),
        small.replace("    cell=1", "    print *, 'unexpected effect'\n    cell=1"),
        small.replace("    real :: work(2)","    real, save :: work(2)"),
        small.replace("call stepper(fn,lo,hi,work(cell),1)", "call stepper(fn,lo,hi,work(cell)+0.0,1)"),
        small.replace("call stepper(fn,lo,hi,work(cell),1)", "call stepper(fn,lo,hi,lo,1)"),
        small.replace("v=total(twice,1.0,3.0,one_panel)","v=1.0+total(twice,1.0,3.0,one_panel)"),
    ):
        src.write_text(text)
        r=run(ff,"--check",src)
        assert r.returncode==1 and not r.stdout,r
