#!/usr/bin/env python3
"""Exercise the type-bound scalar operator path, independent of module generic syntax."""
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

BASE = """module clock_types
    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    private
    public :: tick, make_tick
    type :: tick
        integer :: sec
    contains
        procedure, private :: shift => add_seconds
        procedure, private :: reverse => subtract_seconds
        procedure, private :: dist => difference
        procedure, private :: eq => equal_ticks
        generic :: operator(+) => shift
        generic :: operator(-) => reverse
        generic :: operator(-) => dist
        generic :: operator(.eq.) => eq
    end type
contains
    function make_tick(seconds) result(r)
        integer, intent(in) :: seconds
        type(tick) :: r
        r%sec = seconds
    end function
    function add_seconds(self, delta) result(r)
        class(tick), intent(in) :: self
        real(real64), intent(in) :: delta
        type(tick) :: r
        r%sec = self%sec + int(delta)
    end function
    function subtract_seconds(self, delta) result(r)
        class(tick), intent(in) :: self
        real(real64), intent(in) :: delta
        type(tick) :: r
        r%sec = self%sec - int(delta)
    end function
    function difference(self, other) result(r)
        class(tick), intent(in) :: self
        type(tick), intent(in) :: other
        integer :: r
        r = self%sec - other%sec
    end function
    logical function equal_ticks(self, other) result(r)
        class(tick), intent(in) :: self
        type(tick), intent(in) :: other
        r = self%sec == other%sec
    end function
end module
"""
HEAD = """program p
    use, intrinsic :: iso_fortran_env, only: real64
    use clock_types, only: tick, make_tick
    implicit none
    type(tick) :: a, b, c
    a = make_tick(10)
"""
TAIL = 'end program\n'
BODY = """    b = a + 3.0_real64
    c = b - 1.0_real64
    print '(3(i0,1x),l1)', a%sec, b%sec, c - a, c == b
"""
def run(cmd, cwd):
    p = subprocess.run([str(x) for x in cmd], cwd=cwd, stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=30)
    return p.returncode, p.stdout, p.stderr

cases = [
    ('private_specific_public_op', BASE, BODY, '10 13 2 F\n', None),
    ('generic_public_explicit', BASE.replace('generic :: operator(+)','generic, public :: operator(+)'),
       BODY, '10 13 2 F\n', None),
    ('private_generic', BASE.replace('generic :: operator(+)','generic, private :: operator(+)'),
       BODY, None, 'No matching accessible defined operator'),
    ('unrelated_numeric_kind', BASE, BODY.replace('3.0_real64','3.0'), None, 'No matching accessible defined operator'),
    ('receiver_wrong_side', BASE, BODY.replace('a + 3.0_real64','3.0_real64 + a'), None, 'No matching accessible defined operator'),
    ('direct_private_specific_denied', BASE, BODY.replace('a + 3.0_real64','a%shift(3.0_real64)'),
       None, 'binding'),
    ('unknown_specific', BASE.replace('operator(+) => shift','operator(+) => missing'),
       BODY, None, 'Type-bound operator requires a scalar two-input function'),
]
failures=0
for name,module,body,out,diag in cases:
    with tempfile.TemporaryDirectory() as t:
        cwd=Path(t);m=cwd/'mod.f90';p=cwd/'p.f90'
        m.write_text(module);p.write_text(HEAD+body+TAIL)
        actual=run([candidate,'--check',m,p],cwd)
        if diag is None:
            build=run([gnu,'-std=f2018','-fcheck=all',m,p,'-o','oracle'],cwd)
            oracle=run([cwd/'oracle'],cwd) if build[0]==0 else build
            executed=run([candidate,m,p],cwd)
            good=actual==(0,'','') and oracle==executed==(0,out,'')
            if not good:print('GNU:',repr(oracle),'ffort:',repr(executed))
        else:
            oracle=run([gnu,'-std=f2018','-fsyntax-only',m,p],cwd)
            good=oracle[0]!=0 and actual[0]==1 and not actual[1] and diag.lower() in actual[2].lower()
        if not good:
            print('check:',repr(actual),'GNU:',repr(oracle))
            failures+=1
        print(name,'PASS' if good else 'FAIL')
print(f'{len(cases)-failures}/{len(cases)}')
raise SystemExit(bool(failures))
