"""Checked negative-unit shift and mixed output bindings."""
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
    assert g.stdout.split()==f.stdout.split()==['3','2','5','8'],(g,f)
    print('PASS: input interval counts, output count and interpolated values')
    code=src.read_text()
    tail=wd/'tail.f90'
    tail.write_text(code.replace('result(3)', 'result(4)').replace('    call fill_spacing(3,',
         '    result=-99d0\n    call fill_spacing(4,'))
    g=run(args.gnu,'-std=f2018','-pedantic-errors','-fcheck=all',tail,'-o',exe)
    assert g.returncode==0,g
    g,f=run(exe),run(args.candidate,tail)
    assert g.returncode==f.returncode==0,(g,f)
    assert g.stdout.split()==f.stdout.split()==['3','2','5','8','-99'],(g,f)
    print('PASS: untargeted output cell was not overwritten')

    for label,modified in [
        ('short',code.replace('inserted(1), used','inserted(0), used').replace('    inserted=[1]','')),
        ('mutation',code.replace('    used=0','    inserted(1)=6\n    used=0')),
    ]:
        x=wd/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x)
        assert r.returncode!=0 and not r.stdout,r
        print('PASS:',label)
