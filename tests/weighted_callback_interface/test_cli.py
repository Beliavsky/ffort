"""Check the isolated declaration stage for point/weight function callbacks."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name('case.f90').read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=35)

    case.write_text(source)
    built = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, case), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
    assert actual.stdout.split() == ['7']

    for n, changed in enumerate((
        source.replace('intent(in) :: weight', 'intent(inout) :: weight'),
        source.replace('real, intent(in) :: weight', 'real(8), intent(in) :: weight'),
        source.replace('real :: callback', 'real :: callback(size(point))'),
        source.replace('point(:)', 'point(3)'),
        source.replace('    end interface\n', '    end interface\n    real :: y, sample(3)\n    y = callback(sample,1.0)\n'),
    ), start=1):
        case.write_text(changed)
        rejected = run(ff, '--check', case)
        assert rejected.returncode != 0 and 'Backtrace' not in rejected.stderr, (n, rejected)
        if n==5:
            assert 'requires a saved REAL vector section' in rejected.stderr, rejected
