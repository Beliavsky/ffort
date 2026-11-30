#!/usr/bin/env python3
"""Read-only legacy explicit-shape matrix predicates through the real CLI."""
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
with tempfile.TemporaryDirectory(prefix='ffort-logical-matrix-') as tmp:
    cwd = Path(tmp)
    exe = cwd / 'oracle.exe'
    for r in (run(gnu, '-std=f2018', '-fcheck=all', src, '-o', exe, cwd=cwd),
              run(ffort, '--check', src, cwd=cwd)):
        assert r.returncode == 0 and not r.stderr, r
    for r in (run(exe, cwd=cwd), run(ffort, src, cwd=cwd)):
        assert (r.returncode, r.stdout, r.stderr) == (0, 'matrix predicate passed\n', ''), r
    print('PASS: dynamic, zero-sized and prefix matrix extents; actual unmodified')
    s = src.read_text()
    for name, code, expected_status in (
        ('callee store', s.replace('    ok = good', '    x(1,1) = 2.0d0\n    ok = good'), 1),
        ('callee output', s.replace('    ok = good', "    print '(a)', 'forbidden'\n    ok = good"), 1),
        ('insufficient backing', s.replace('is_binary(3,1,x)', 'is_binary(4,2,x)'), 2),
    ):
        file = cwd / 'case.f90'
        file.write_text(code)
        r = run(ffort, *(['--check'] if expected_status == 1 else []), file, cwd=cwd)
        assert r.returncode == expected_status and not r.stdout and r.stderr, (name, r)
        print('PASS: rejects ' + name)
