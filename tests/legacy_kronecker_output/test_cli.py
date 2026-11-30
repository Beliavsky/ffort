import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda p: Path(p).resolve())
p.add_argument('--gnu', required=True, type=lambda p: Path(p).resolve())
args = p.parse_args()
case = Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / 'oracle'

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', case, '-o', exe)
    assert g.returncode == 0, g
    o = run(exe)
    f = run(args.candidate, case)
    assert o.returncode == f.returncode == 0 and o.stdout.split() == f.stdout.split() == ['3', '6', '5', '10'], (o, f)
    print('PASS: asymmetric products and column-major output')
    src = wd / 'invalid.f90'
    src.write_text(case.read_text().replace('c(i,j)=', 'a(1,1)=0.0d0\n                    c(i,j)='))
    f = run(args.candidate, '--check', src)
    assert f.returncode == 1 and not f.stdout, f
    print('PASS: input matrix mutation remains rejected')
