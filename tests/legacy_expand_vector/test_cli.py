"""One-dimensional expansion with two independently checked sizes."""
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
    assert g.stdout.split()==f.stdout.split()==['0','2','4','6','8','10','12','-99'],(g,f)
    print('PASS: expanded vector and intact output tail')
    code=src.read_text()
    for label,modified in [
        ('short',code.replace('output(8)','output(6)')),
        ('overflow',code.replace('densify(3,x,2,','densify(3,x,2147483647,')),
        ('mutation',code.replace('    k=0','    x(1)=99d0\n    k=0')),
    ]:
        x=wd/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x)
        assert r.returncode!=0 and not r.stdout,r
        print('PASS:',label)
