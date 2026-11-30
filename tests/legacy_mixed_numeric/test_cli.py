"""Mixed-kind integer/real arrays in a checked legacy function."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument('--candidate',required=True,type=lambda s:Path(s).resolve())
p.add_argument('--gnu',required=True,type=lambda s:Path(s).resolve())
args=p.parse_args()
src=Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as tmp:
    wd=Path(tmp)
    def run(*argv):
        return subprocess.run(argv,cwd=wd,capture_output=True,text=True,timeout=30)
    exe=wd/'ref'
    g=run(args.gnu,'-std=f2018','-pedantic-errors','-fcheck=all',src,'-o',exe)
    assert g.returncode==0,g
    g,f=run(exe),run(args.candidate,src)
    assert f.returncode==g.returncode==0,(g,f)
    assert g.stdout.split()==f.stdout.split()==['4'],(g,f)
    print('PASS: INTEGER(4), INTEGER(8) and REAL(8) arrays with independent checked extents')
    code=src.read_text()
    for label,modified in [
        ('short',code.replace('counts(3)','counts(2)').replace('[2,-1,4]','[2,-1]')),
        ('mutation',code.replace('    weighted=','    counts(1)=0\n    weighted=')),
    ]:
        x=wd/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x)
        assert r.returncode!=0 and not r.stdout,r
        print('PASS:',label)
