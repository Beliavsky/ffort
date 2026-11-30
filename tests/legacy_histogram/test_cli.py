"""Histogram with a zero-origin INTEGER output and checked upper extent."""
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
    assert g.stdout.split() == f.stdout.split() == ['1','1','0','1','1','0','1','2','3'], (g, f)
    print('PASS: histogram counts and boundary vectors')
    code = src.read_text()
    for label,modified,needle in [
        ('short',code.replace('bin(0:4)', 'bin(0:3)'), 'fewer elements'),
        ('overflow',code.replace('histogram(4,data,3,', 'histogram(4,data,2147483647,'), 'overflow'),
        ('extent_write',code.replace('    bin(:)=0','    nb=1\n    bin(:)=0'), ''),
        ('input_write',code.replace('    bin(:)=0','    x(1)=1d0\n    bin(:)=0'), ''),
    ]:
        x=work/(label+'.f90')
        x.write_text(modified)
        r=run(args.candidate,x)
        assert r.returncode!=0 and needle in r.stderr.lower() and not r.stdout,r
        print('PASS:',label)
