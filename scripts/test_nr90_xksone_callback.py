"""Check the untouched archived XKSONE callback and KSONE on authored inputs."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--candidate', required=True, type=Path)
    p.add_argument('--gnu', required=True)
    args = p.parse_args()
    with tempfile.TemporaryDirectory(prefix='nr90-xksone-callback-') as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        r = root / 'f90' / 'recipes'
        files = [r / (name + '.f90') for name in (
            'nrtype', 'nrutil', 'nr', 'gammln', 'gcf', 'gser', 'gammp', 'erf', 'probks', 'sort', 'ksone')]
        src = (root / 'f90' / 'examples' / 'xksone.f90').read_bytes()
        has_main = re.search(rb'(?i)end[ \t]+program[ \t]+xksone', src)
        assert has_main, 'missing archived driver'
        defn = re.search(rb'(?im)^[ \t]*function func\(x\).*\Z', src[has_main.end():], re.S)
        assert defn and re.search(rb'(?im)^\s*end function func\s*\Z', defn.group()), 'missing archived callback'
        probe = root / 'probe.f90'
        probe.write_bytes(b'''program probe
    use nrtype
    use nr, only : ksone
    implicit none
    interface
        function func(x)
            use nrtype
            real(sp), intent(in), dimension(:) :: x
            real(sp), dimension(size(x)) :: func
        end function
    end interface
    real(sp) :: x(6), d, p
    x = [2.0_sp, -1.0_sp, 0.0_sp, -2.0_sp, 1.0_sp, 0.5_sp]
    call ksone(x,func,d,p)
    print '(6f8.3)', x
    print '(2es18.9)', d,p
end program
''' + defn.group())
        exe = root / 'reference.exe'

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=80)

        built = run(args.gnu, '-O0', '-fcheck=all', '-ffpe-trap=invalid,zero,overflow', *files, probe, '-o', exe)
        assert built.returncode == 0, built
        actual, reference = run(args.candidate.resolve(), *files, probe), run(exe)
        assert actual.returncode == reference.returncode == 0, (actual, reference)
        assert actual.stdout == reference.stdout, (actual, reference)
        print('PASS unchanged XKSONE callback and KSONE: sorted input and both statistics match GNU')


if __name__ == '__main__':
    main()
