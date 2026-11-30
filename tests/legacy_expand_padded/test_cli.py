"""Checked one-dimensional expansion with endpoint padding."""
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
    assert g.stdout.split()==f.stdout.split()==['-2','1','4','7','10','16','22','28','-198'],(g,f)
    print('PASS: before/after padding, irregular spacing and untouched tail')
    code=src.read_text()
    for label,modified,needle in [
        ('short',code.replace('output(9)','output(7)'),'fewer elements'),
        ('overflow',code.replace('pad_spacing(3,x,2,1,1,','pad_spacing(3,x,2147483647,1,1,'),'overflow'),
        ('mutation',code.replace('    delta=(x(2)','    before=0\n    delta=(x(2)'),''),
    ]:
        x=wd/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x)
        assert r.returncode!=0 and needle in r.stderr.lower() and not r.stdout,r
        print('PASS:',label)
