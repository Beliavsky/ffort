"""Verify row, column, block and empty scalar fills on persistent owned matrices."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name('case.f90').read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'reference.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=35)

    case.write_text(source)
    build = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
    assert build.returncode == 0, build
    actual, expected = run(ff, case), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
    values = [0,1,0,0,1,2,0,1,2,4,4,4]
    expected_vals = values + values
    assert [int(float(x)) for x in actual.stdout.split()] == expected_vals, actual

    for changed in (
        source.replace('a(2,:) = 1.0','a(2,:) = [1.0,1.0,1.0,1.0]'),
        source.replace('a(2,:) = 1.0','a(2,1:4:2) = 1.0'),
        source.replace('a(2,:) = 1.0','a(2,:) = sum(a)'),
    ):
        case.write_text(changed)
        rejected = run(ff, '--check', case)
        assert rejected.returncode != 0 and 'Backtrace' not in rejected.stderr, rejected

    case.write_text(source.replace('column = 4', 'column = 5'))
    rejected = run(ff, case)
    assert rejected.returncode != 0 and not rejected.stdout and 'bound' in rejected.stderr.lower(), rejected

    integer_case = source.replace('real, save :: a', 'integer, save :: a').replace('12f4.0','12i4')
    logical_case = source.replace('real, save :: a', 'logical, save :: a').replace('12f4.0','12l4')
    logical_case = logical_case.replace('real, parameter :: marker = 4.0', 'logical, parameter :: marker = .true.')
    for old, new in (('= 0.0','= .false.'),('= 1.0','= .true.'),('= 2.0','= .true.'),('= 99.0','= .true.')):
        logical_case = logical_case.replace(old,new)
    double_case = source.replace('real, save :: a', 'real(8), save :: a')
    for converted, exact in (
        (double_case, [str(x)+'.' for x in expected_vals]),
        (integer_case, list(map(str, expected_vals))),
        (logical_case, ['T' if x else 'F' for x in expected_vals]),
    ):
        case.write_text(converted)
        built = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
        assert built.returncode == 0, built
        actual, expected = run(ff, case), run(exe)
        assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
        assert actual.stdout.split() == exact, actual
