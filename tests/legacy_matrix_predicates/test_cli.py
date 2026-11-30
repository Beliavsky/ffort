#!/usr/bin/env python3
"""Validate paired REAL(8) matrix predicates and pure section reductions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', type=Path, required=True)
p.add_argument('--gnu', type=Path, required=True)
a = p.parse_args()
ffort = a.candidate.resolve(strict=True)
gnu = a.gnu.resolve(strict=True)
src = Path(__file__).resolve().with_name('witness.f90')

def run(*args, cwd):
    return subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=30)
with tempfile.TemporaryDirectory(prefix='ffort-matrix-reductions-') as tmp:
    cwd = Path(tmp)
    exe = cwd / 'oracle.exe'
    for r in (run(gnu, '-std=f2018', '-fcheck=all', src, '-o', exe, cwd=cwd),
              run(ffort, '--check', src, cwd=cwd)):
        assert r.returncode == 0 and not r.stderr, r
    for r in (run(exe, cwd=cwd), run(ffort, src, cwd=cwd)):
        assert (r.returncode, r.stdout, r.stderr) == (0, 'matrix predicate passed\n', ''), r
    print('PASS: pair, readonly prefixes, empty extent, ANY/ALL and AINT')
    s = src.read_text()
    changes = (
        ('second operand store', s.replace('    good = .true.', '    s(1,1) = 4.0d0\n    good = .true.'), 1),
        ('array section escaping to output', s.replace('    in_range =', '    print *, r(1:m,1:n)\n    in_range ='), 1),
        ('short second actual', s.replace('small_delta(3,1,r,s)', 'small_delta(3,2,r,s(:,1:1))'), 1),
    )
    for name, code, status in changes:
        f = cwd / 'case.f90'
        f.write_text(code)
        r = run(ffort, '--check', f, cwd=cwd)
        assert r.returncode == status and not r.stdout and r.stderr, (name, r)
        print('PASS: rejects ' + name)
