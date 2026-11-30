"""Transfer a verified read-only point/weight target through both relay profiles."""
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
    args = ', 0, 18, 1, -1, estimate, sd, chi2' if wide else ''
    main = f"""
program witness
    use relay_api, only: relay
    implicit none
    interface
        function score(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: score
        end function
    end interface
    real :: point(2), estimate, sd, chi2
    point=[2.0,5.0]
    call relay(point, score{args})
    if (any(point/=[2.0,5.0])) error stop 1
end program
"""
    target = """
function score(x, weight)
    implicit none
    real, intent(in) :: x(:)
    real, intent(in) :: weight
    real :: score
    score = sum(x)+4.0*weight
end function
"""
    outputs = 'estimate = 0.0\nsd = 0.0\nchi2 = 0.0\n' if wide else ''
    return api + main + body + outputs + "print '(i2)', int(sum(point))\nend subroutine\n" + target



with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=35)

    for wide in (False, True):
        source = witness(wide)
        case.write_text(source)
        built = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
        assert built.returncode == 0, built
        actual, expected = run(ff, case), run(exe)
        assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
        assert actual.stdout.split() == ['7']
        for negative in (
            source.replace('point, score', 'point, (score)'),
            source.replace('    score = sum(x)', '    print *, x\n    score = sum(x)'),
            source.replace('    score = sum(x)', '    real :: local(size(x))\n    score = sum(x)'),
        ):
            case.write_text(negative)
            denied = run(ff, '--check', case)
            assert denied.returncode != 0 and 'Backtrace' not in denied.stderr, denied
