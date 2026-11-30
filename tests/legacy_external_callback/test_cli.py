#!/usr/bin/env python3
"""Checked legacy external callback through ffort's ordinary executable."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', type=Path, required=True)
p.add_argument('--gnu', type=Path, required=True)
args = p.parse_args()
candidate = args.candidate.resolve(strict=True)
gnu = args.gnu.resolve(strict=True)
cases = Path(__file__).resolve().parent / 'cases'

def run(cwd, *items):
    return subprocess.run(items, cwd=cwd, text=True, capture_output=True,
                          stdin=subprocess.DEVNULL, timeout=45)

def positive(cwd, name, expected):
    src = cases / (name + '.f90')
    exe = cwd / (name + '.exe')
    for proc in (run(cwd, gnu, '-std=f2018', '-fcheck=all', src, '-o', exe),
                 run(cwd, candidate, '--check', src)):
        assert proc.returncode == 0 and not proc.stderr, (name, proc)
    for proc in (run(cwd, exe), run(cwd, candidate, src)):
        assert proc.returncode == 0 and not proc.stderr, (name, proc)
        values = list(map(float, proc.stdout.split()))
        assert len(values) == len(expected), (name, values)
        assert all(math.isclose(a, b, rel_tol=0.0, abs_tol=1e-5)
                   for a, b in zip(values, expected)), (name, values)
    print('PASS', name)

def negative(cwd, name, phase, phrase):
    flags = ('--check',) if phase == 1 else ()
    proc = run(cwd, candidate, *flags, cases / (name + '.f90'))
    assert proc.returncode == phase and not proc.stdout and phrase in proc.stderr, (name, proc)
    print('PASS', name)

with tempfile.TemporaryDirectory(prefix='ffort-procedure-dummy-') as tmp:
    cwd = Path(tmp)
    positive(cwd, 'legacy_callback', [360.0])
    positive(cwd, 'hessian', [4.0, 3.0, 3.0, 10.0, 2.0, -3.0])
    negative(cwd, 'missing_external', 1, 'Callback actual')
    negative(cwd, 'wrong_shape', 1, 'Unsupported standalone external SUBROUTINE dummy profile')
    negative(cwd, 'nested_expr', 1, 'Callback CALL requires')
    negative(cwd, 'target_write', 1, 'INTENT(IN)')
    negative(cwd, 'short_prefix', 2, 'vector prefix exceeds')
    negative(cwd, 'undefined_prefix', 2, 'read of uninitialized array element')
