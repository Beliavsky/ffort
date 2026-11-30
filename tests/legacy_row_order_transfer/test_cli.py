"""Checked product vector paired with a rank-two matrix in a legacy call."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
src = Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as d:
    work = Path(d)
    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, text=True, timeout=30)

    exe = work / 'ref'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
    assert g.returncode == 0, g
    g, f = run(exe), run(args.candidate, src)
    assert f.returncode == g.returncode == 0, (g, f)
    assert g.stdout.split() == f.stdout.split() == ['1','4','2','5','3','6','99'], (g, f)
    print('PASS: rectangular row-to-column transfer with preserved input tail')
    code = src.read_text()
    for label,changed,diagnostic in [
        ('short', code.replace('input(7),a', 'input(5),a').replace('5d0,6d0,99d0','5d0'), 'fewer elements'),
        ('overflow', code.replace('from_rows(2,3,input', 'from_rows(1073741824,2,input'), 'overflow'),
        ('mutation', code.replace('    k=0','    n=1\n    k=0'), ''),
    ]:
        path = work / (label+'.f90')
        if label=='short':
            changed=changed.replace('.or.input(7)/=99d0','').replace(',int(input(7))','')
        path.write_text(changed)
        f=run(args.candidate,path)
        assert f.returncode!=0 and diagnostic in f.stderr.lower() and not f.stdout, f
        print('PASS:', label)
