"""Check a declared/defined SIZE mismatch with an enforced equal-length contract."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
spec = Path(__file__).with_name('case.f90').read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    path, exe = wd / 'case.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    path.write_text(spec)
    built = run(gnu, '-std=f2018', '-fcheck=all', path, '-o', exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, path), run(exe)
    assert actual.returncode == expected.returncode == 0, (actual, expected)
    assert actual.stdout == expected.stdout, (actual, expected)
    assert actual.stdout.split() == ['5.0', '9.0', '8.0', '1.0', '11.0']

    unequal = spec.replace('result = blend(a,b)', 'result(1:2) = blend(a,b(1:2))')
    unequal = unequal.replace('    blend_values =', '    error stop 37\n    blend_values =')
    path.write_text(unequal)
    checked = run(ff, '--check', path)
    assert checked.returncode == 0, checked
    rejected = run(ff, path)
    assert rejected.returncode != 0 and 'require equal actual array extents' in rejected.stderr, rejected
    assert rejected.returncode != 37 and 'error stop 37' not in rejected.stderr.lower(), rejected

    # A separate test of an unequal caller with exactly matching declaration
    # and definition. The special contract must not be inferred gratuitously.
    valid = spec.replace('        real :: blend_values(size(left))', '        real :: blend_values(size(right))')
    valid = valid.replace('    blend_values = 2.0*left + right', '    blend_values = left(:size(right)) + right')
    valid = valid.replace('result = blend(a,b)', 'result = 0.0\n    result(1:2) = blend(a,b(1:2))')
    path.write_text(valid)
    built = run(gnu, '-std=f2018', '-fcheck=all', path, '-o', exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, path), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)

    # INTEGER vectors do not qualify for the restricted alternate-bound ABI.
    integer = spec.replace('real', 'integer').replace('2.0*left', '2*left')
    for literal in ('3.0', '1.0', '2.0', '7.0', '4.0'):
        integer = integer.replace(literal, literal[:-2])
    integer = integer.replace('3f6.1', '3i6').replace('2f6.1', '2i6')
    path.write_text(integer)
    denied = run(ff, '--check', path)
    assert denied.returncode != 0 and 'blend' in denied.stderr and 'Backtrace' not in denied.stderr, denied
