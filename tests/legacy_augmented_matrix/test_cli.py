"""Checked n+nrhs specification expressions and row-swap copyback."""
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
    assert g.stdout.split() == f.stdout.split() == ['2', '1', '4', '3', '6', '5', '0'], (g, f)
    print('PASS: augmented matrix row swap and status copyback')

    solve = src.with_name('solve2.f90')
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', solve, '-o', executable)
    assert g.returncode == 0, g
    g, f = run(executable), run(args.candidate, solve)
    assert g.returncode == f.returncode == 0, (g, f)
    assert g.stdout.split() == f.stdout.split() == ['2', '3', '0', '7', '9', '1'], (g, f)
    print('PASS: pivoting and singular early return')

    code = src.read_text()
    for name, mutated, diagnostic in [
        ('short', code.replace('call swap_rows(2,1,', 'call swap_rows(2,2,'), 'fewer elements'),
        ('overflow', code.replace('call swap_rows(2,1,', 'call swap_rows(2,2147483647,'), 'overflow'),
        ('mutation', code.replace('    t(1:n+nrhs)=', '    nrhs=0\n    t(1:n+nrhs)='), ''),
        ('alias', code.replace('    call swap_rows(2,1,a,info)', '    info=1\n    call swap_rows(2,info,a,info)'), 'nonaliased'),
    ]:
        x = wd / (name+'.f90')
        x.write_text(mutated)
        r = run(args.candidate, x)
        assert r.returncode != 0 and diagnostic in r.stderr.lower() and not r.stdout, r
        print('PASS:', name)
