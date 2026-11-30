"""Legacy ordinary procedures: scoped automatic numeric scratch arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
suite = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    for name, wanted in [('case.f90', ['3']), ('rectangular.f90', ['10']), ('early_scratch.f90', ['10'])]:
        src = suite / name
        oracle = wd / 'gnu'
        g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', oracle)
        assert g.returncode == 0, g
        ref, got = run(oracle), run(args.candidate, src)
        assert ref.returncode == got.returncode == 0, (ref, got)
        assert ref.stdout.split() == got.stdout.split() == wanted, (ref, got)
        print('PASS:', name)

    text = (suite / 'rectangular.f90').read_text()
    escaped = wd / 'changed_extent.f90'
    escaped.write_text(text.replace('    scratch=transpose(a)', '    n=1\n    scratch=transpose(a)'))
    r = run(args.candidate, '--check', escaped)
    assert r.returncode != 0, r
    print('PASS: writable extent remains rejected')
