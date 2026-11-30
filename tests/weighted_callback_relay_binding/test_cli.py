"""Check both declarative relay profiles for a read-only point/weight callback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()


def witness(wide):
    suffix = ', mode, draws, passes, verbose, estimate, sd, chi2' if wide else ''
    more = """
    integer, intent(in) :: mode, draws, passes, verbose
    real, intent(out) :: estimate, sd, chi2""" if wide else ''
    body = f"""
subroutine relay(point, callback{suffix})
    implicit none
    real, intent(in) :: point(:){more}
    interface
        function callback(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: callback
        end function
    end interface
"""
    api = 'module relay_api\ninterface\n' + body + 'end subroutine\nend interface\nend module\n'
    main = """
program witness
    use relay_api, only: relay
    implicit none
    print '(i2)', 7
end program
"""
    outputs = 'estimate = 0.0\nsd = 0.0\nchi2 = 0.0\n' if wide else ''
    return api + main + body + outputs + 'end subroutine\n', api + main


with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=35)

    for wide in (False, True):
        source, start = witness(wide)
        case.write_text(source)
        built = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
        assert built.returncode == 0, built
        actual, expected = run(ff, case), run(exe)
        assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
        assert actual.stdout.split() == ['7']
        # The separate definition's nested callback ABI and ordinary
        # data roles must match the original module prototype.
        altered = source[len(start):].replace('callback(x, weight)', 'callback(x, rate)', 1).replace(
            ':: weight', ':: rate', 1)
        case.write_text(start + altered)
        rejected = run(ff, '--check', case)
        assert rejected.returncode != 0 and 'Inconsistent module INTERFACE for relay' in rejected.stderr, rejected
        if wide:
            case.write_text(start + source[len(start):].replace('intent(in) :: mode', 'intent(inout) :: mode', 1))
            rejected = run(ff, '--check', case)
            assert rejected.returncode != 0 and 'Inconsistent module INTERFACE for relay' in rejected.stderr, rejected
