"""Bundled REAL(8) square-matrix leaf function with one dimension formal."""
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
    assert g.stdout.split() == f.stdout.split() == ['15', '0'], (g, f)
    print('PASS: square read-only diagonal reduction, rebased caller bounds, and empty extent')
    for name, statement in [('extent', 'n=1'), ('input', 'a(1,1)=0d0')]:
        x = wd / (name + '.f90')
        x.write_text(src.read_text().replace('    diagonal_sum=0d0', '    '+statement+'\n    diagonal_sum=0d0'))
        f = run(args.candidate, '--check', x)
        assert f.returncode != 0 and not f.stdout, f
        print('PASS: rejects mutation of the', name)
