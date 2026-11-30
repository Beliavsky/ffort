"""Checked flat m*n workspace, local allocation, and partial-copyback tests."""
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
    wd = Path(d)
    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    executable = wd / 'ref'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', executable)
    assert g.returncode == 0, g
    g, f = run(executable), run(args.candidate, src)
    assert g.returncode == f.returncode == 0, (g, f)
    assert g.stdout.split() == f.stdout.split() == ['1', '3', '5', '2', '4', '6', '91'], (g, f)
    print('PASS: 2-by-3 transpose, untouched tail and zero-size input')

    code = src.read_text()
    for name, changed, diagnostic in [
        ('overflow', code.replace('call turn(2,3,a)', 'call turn(1073741824,2,a)'), 'overflow'),
        ('short', code.replace('call turn(2,3,a)', 'call turn(2,4,a)'), 'fewer elements'),
        ('mutation', code.replace('allocate(work(m*n))', 'm=0\n    allocate(work(m*n))'), ''),
    ]:
        x = wd / (name + '.f90')
        x.write_text(changed)
        f = run(args.candidate, x)
        assert f.returncode != 0 and diagnostic in f.stderr.lower() and not f.stdout, f
        print('PASS:', name)
