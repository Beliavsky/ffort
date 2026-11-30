#!/usr/bin/env python3
"""Independent GNU checks of a type with more than sixteen specific bindings."""
import argparse
from pathlib import Path
import subprocess
import tempfile

HEAD = """module bounded_methods
    use, intrinsic :: iso_fortran_env, only: int64
    implicit none
    private
    public :: box
    type :: box
        integer :: x
    contains
"""
BODY = """    end type
contains
    pure integer function first(self)
        class(box), intent(in) :: self
        first = self%x
    end function
    pure integer function after16(self)
        class(box), intent(in) :: self
        after16 = self%x + 100
    end function
    pure subroutine increase(self, delta)
        class(box), intent(inout) :: self
        integer, intent(in) :: delta
        self%x = self%x + delta
    end subroutine
    pure integer function add_box(self, other)
        class(box), intent(in) :: self
        type(box), intent(in) :: other
        add_box = self%x + other%x + 1000
    end function
    pure integer(int64) function final_value(self)
        class(box), intent(in) :: self
        final_value = 9007199254740993_int64 + self%x
    end function
end module

program exercise
    use bounded_methods, only: box
    implicit none
    type(box) :: a, b
    a = box(4)
    b = box(8)
    print '(3(i0,1x))', a%m01(), a%m16(), a%m17()
    call a%bump(3)
    print '(i0,1x,i0)', a%x, a + b
    print '(i0)', a%tail()
end program
"""
EXPECTED = "4 4 104\n7 1015\n9007199254741000\n"
METHODS = ''.join(
    f'        procedure :: m{i:02d} => {"after16" if i == 17 else "first"}\n'
    for i in range(1, 30)
)
BINDINGS = """        procedure, private :: plus_impl => add_box
        procedure :: bump => increase
        procedure :: tail => final_value
"""

def source(extra=""):
    return HEAD + METHODS + BINDINGS + extra + "        generic :: operator(+) => plus_impl\n" + BODY


def run(argv, cwd):
    p = subprocess.run([str(a) for a in argv], cwd=cwd, stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=45)
    return p.returncode, p.stdout, p.stderr


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--candidate', type=Path)
    ap.add_argument('--gnu', type=Path, required=True)
    a = ap.parse_args()
    gnu = a.gnu.resolve(strict=True)
    ffort = a.candidate.resolve(strict=True) if a.candidate else None
    flags = [gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all']
    cases = [
        ('binding-slots-16-17-and-32', source(), EXPECTED, None),
        ('binding-33-overflow', source('        procedure :: beyond => first\n'), EXPECTED,
         'Type binding limit exceeded (32)'),
        ('private-specific-at-slot-30', source().replace('a + b', 'a%plus_impl(b)'), None, 'private'),
        ('duplicate-past-old-limit', source().replace('m29 => first', 'm17 => first'), None, 'duplicate'),
    ]
    with tempfile.TemporaryDirectory(prefix='binding-capacity-oracle-') as tmp:
        d = Path(tmp)
        for name, src, expected, error in cases:
            path = d / f'{name}.f90'
            path.write_text(src)
            if expected is not None:
                build = run([*flags, path, '-o', d/'oracle'], d)
                assert build == (0, '', ''), (name, build)
                ref = run([d/'oracle'], d)
                assert ref == (0, expected, ''), (name, ref)
            else:
                syntax = run([*flags, '-fsyntax-only', path], d)
                assert syntax[0] != 0 and not syntax[1], (name, syntax)
            if ffort:
                actual = run([ffort, '--check', path], d)
                if error:
                    assert actual[0] == 1 and not actual[1] and error.lower() in actual[2].lower(), (name, actual)
                else:
                    assert actual == (0, '', ''), (name, actual)
                    result = run([ffort, path], d)
                    assert result == ref, (name, result, ref)
            print(name, 'PASS'+(' GNU/FortFront' if ffort else ' GNU oracle'))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
