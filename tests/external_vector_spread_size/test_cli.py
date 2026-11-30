"""Check computed, read-only vector actuals with SPREAD and descriptor SIZE."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
case = Path(__file__).with_name('case.f90').read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    src, exe = wd / 'case.f90', wd / 'reference.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    for name in ('case.f90', 'nested.f90'):
        src.write_text(Path(__file__).with_name(name).read_text())
        prepared = run(gnu, '-std=f2018', '-fcheck=all', src, '-o', exe)
        assert prepared.returncode == 0, prepared
        actual, want = run(ff, src), run(exe)
        assert actual.returncode == want.returncode == 0 and actual.stdout == want.stdout, (actual, want)
        assert actual.stdout.split() == ['4.50', '1.50', '0.50', '4.50', '2.00', '-1.00', '0.00', '-2.00', '0']

    # A scalar external function cannot slip into the checked value tree.
    src.write_text(case.replace('implicit none\n    real(8) :: x(4)',
                                'implicit none\n    integer, external :: copies\n    real(8) :: x(4)')
                       .replace('1,size(x)', '1,copies()') + '''
integer function copies()
    implicit none
    print *, 'observable side effect'
    copies = 4
end function
''')
    prepared = run(gnu, '-std=f2018', '-fcheck=all', src, '-o', exe)
    assert prepared.returncode == 0 and 'observable side effect' in run(exe).stdout, prepared
    actual = run(ff, '--check', src)
    assert actual.returncode != 0 and 'observable side effect' not in actual.stdout, actual
    assert 'Backtrace' not in actual.stderr, actual
print('PASS read-only SPREAD actuals including zero extent and a rejected nested user call')
