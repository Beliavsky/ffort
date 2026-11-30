"""Legacy read-only bounded array and scalar inputs with integer function result."""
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

    exe = work/'ref'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
    assert g.returncode == 0, g
    g, f = run(exe), run(args.candidate, src)
    assert f.returncode == g.returncode == 0, (g, f)
    assert g.stdout.split() == f.stdout.split() == ['-1','3','4'], (g, f)
    print('PASS: integer bracket result with scalar and array inputs')
    code = src.read_text()
    for label,modified,flag in [
        ('extent_write',code.replace('    if(value<','    n=1\n    if(value<'),'--check'),
        ('scalar_write',code.replace('    if(value<','    value=8d0\n    if(value<'),'--check'),
        ('array_write',code.replace('    if(value<','    x(1)=1d0\n    if(value<'),'--check'),
        ('short',code.replace('bracket(5,x','bracket(6,x'),None),
    ]:
        x=work/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x) if flag is None else run(args.candidate,flag,x)
        assert r.returncode!=0 and not r.stdout,r
        print('PASS:',label)
