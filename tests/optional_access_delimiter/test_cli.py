#!/usr/bin/env python3
"""Check that PUBLIC and PRIVATE name lists do not require ::."""
import argparse
from pathlib import Path
import subprocess
import tempfile

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--candidate', type=Path, required=True)
ap.add_argument('--gnu', type=Path, required=True)
args = ap.parse_args()
candidate = args.candidate.resolve(strict=True)
gnu = args.gnu.resolve(strict=True)

MODULE = """module m
    implicit none
    private ! Set the module default, not a named restriction.
    private hidden, hidden2
    public visible, &
           visible2
    integer, parameter :: hidden = 4, hidden2 = 7
contains
    integer function visible()
        visible = hidden + hidden2
    end function visible
    integer function visible2()
        visible2 = visible() + 1
    end function visible2
end module m
"""
MAIN = """program p
    use m, only: visible, visible2
    implicit none
    print '(i0,1x,i0)', visible(), visible2()
end program p
"""
HIDDEN_MODULE = """module m
    implicit none
    private hidden
    integer, parameter :: hidden = 4
end module m
"""
HIDDEN_MAIN = """program p
    use m, only: hidden
    implicit none
    print '(i0)', hidden
end program p
"""
EMPTY = 'program p\nimplicit none\nend program p\n'

def run(cwd, cmd):
    proc = subprocess.run([str(x) for x in cmd], cwd=cwd, stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=30)
    return proc.returncode, proc.stdout, proc.stderr

cases = [
    ('without_colons', MODULE, MAIN, '11 12\n', None),
    ('with_colons', MODULE.replace('private hidden', 'private :: hidden')
                    .replace('public visible', 'public :: visible'), MAIN, '11 12\n', None),
    ('hidden_name_not_importable', HIDDEN_MODULE, HIDDEN_MAIN, None, 'ONLY name is absent or PRIVATE'),
    ('duplicate_default', 'module m\nprivate\npublic\nend module m\n', EMPTY,
     None, 'Default module accessibility specified more than once'),
    ('empty_colon_requires_name', 'module m\nprivate ::\nend module m\n', EMPTY,
     None, 'Expected a nonreserved name'),
    ('duplicate_named', HIDDEN_MODULE.replace('private hidden', 'private hidden\npublic :: hidden'),
     EMPTY, None, 'Accessibility specified more than once'),
]

failures = 0
for name, module, main, out, diagnostic in cases:
    with tempfile.TemporaryDirectory() as scratch:
        cwd = Path(scratch)
        m, p = cwd / 'm.f90', cwd / 'p.f90'
        m.write_text(module)
        p.write_text(main)
        # Native linking/running is limited to the authored positive cases.
        if diagnostic is None:
            oracle_build = run(cwd, [gnu, '-std=f2018', m, p, '-o', 'oracle'])
            expected = run(cwd, [cwd/'oracle']) if oracle_build[0] == 0 else oracle_build
            checked = run(cwd, [candidate, '--check', m, p])
            actual = run(cwd, [candidate, m, p])
            ok = expected == actual == (0, out, '') and checked == (0, '', '')
        else:
            expected = run(cwd, [gnu, '-std=f2018', '-fsyntax-only', m, p])
            actual = run(cwd, [candidate, '--check', m, p])
            ok = expected[0] != 0 and actual[0] == 1 and not actual[1] and diagnostic in actual[2]
        print(f'{name}: {"PASS" if ok else "FAIL"}')
        if not ok:
            failures += 1
            print(f'  GNU {expected!r}\n  ffort {actual!r}')

print(f'{len(cases)-failures}/{len(cases)}')
raise SystemExit(bool(failures))
