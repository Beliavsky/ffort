"""Check unchanged Numerical Recipes ERF through its generic GAMMP dependency."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--candidate', required=True, type=Path)
    parser.add_argument('--gnu', required=True)
    args = parser.parse_args()
    candidate = args.candidate.resolve()
    with tempfile.TemporaryDirectory(prefix='nr90-erf-extent-') as tmp:
        wd = Path(tmp)
        extract(args.archive.resolve(), wd)
        names = ('nrtype', 'nrutil', 'nr', 'gammln', 'gcf', 'gser', 'gammp', 'erf')
        files = [wd / 'f90' / 'recipes' / (name + '.f90') for name in names]
        harness = wd / 'probe.f90'
        harness.write_text("""program probe
    use nrtype, only: sp
    use nr, only: erf
    implicit none
    real(sp) :: x(5), y(5), empty(0)
    x = [2.0_sp, -1.0_sp, 0.0_sp, -2.0_sp, 1.0_sp]
    y = erf(x)
    print '(5f14.9)', y
    empty = erf(x(:0))
    if (any(x /= [2.0_sp, -1.0_sp, 0.0_sp, -2.0_sp, 1.0_sp])) error stop 1
end program
""", encoding='ascii')
        exe = wd / 'reference.exe'

        def run(*cmd):
            return subprocess.run(cmd, cwd=wd, capture_output=True, timeout=45)

        built = run(args.gnu, '-O0', '-fcheck=all', '-ffpe-trap=invalid,zero,overflow', *files, harness, '-o', exe)
        assert built.returncode == 0, built
        actual, expected = run(candidate, *files, harness), run(exe)
        assert actual.returncode == expected.returncode == 0, (actual, expected)
        assert actual.stdout == expected.stdout, (actual, expected)
        print('PASS unchanged ERF and GAMMP: five nonempty outputs and empty input against GNU')


if __name__ == '__main__':
    main()
