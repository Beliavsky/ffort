"""Counts-only histogram with no separate bin-boundaries array."""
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
    assert g.stdout.split()==f.stdout.split()==['1','1','0','1','1','-1'],(g,f)
    print('PASS: counts-only histogram and intact output tail')

    endpoint=src.with_name('endpoints.f90')
    g=run(args.gnu,'-std=f2018','-pedantic-errors','-fcheck=all',endpoint,'-o',exe)
    assert g.returncode==0,g
    g,f=run(exe),run(args.candidate,endpoint)
    assert f.returncode==g.returncode==0,(g,f)
    assert g.stdout.split()==f.stdout.split()==['1','2','2','2','-9'],(g,f)
    print('PASS: exact upper endpoint follows the original NINT rule')
    code=src.read_text()
    for label,modified,needle in [
        ('short',code.replace('counts(0:5)','counts(0:3)'),'fewer elements'),
        ('overflow',code.replace('3d0,3,counts','3d0,2147483647,counts'),'overflow'),
        ('input_write',code.replace('    counts(:)=0','    lo=0d0\n    counts(:)=0'),''),
    ]:
        alt=wd/(label+'.f90')
        alt.write_text(modified)
        f=run(args.candidate,alt)
        assert f.returncode!=0 and needle in f.stderr.lower() and not f.stdout,f
        print('PASS:',label)
