"""Test real transfers past the old 64-argument ceiling, not just parsing."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--candidate', required=True, type=lambda p: Path(p).resolve())
parser.add_argument('--gnu', required=True, type=lambda p: Path(p).resolve())
options = parser.parse_args()

def source(n, external):
    groups = [list(range(i, min(i + 8, n + 1))) for i in range(1, n + 1, 8)]
    names = lambda group: ','.join(f'a{i}' for i in group)
    wrapped = ', &\n    '.join(map(names, groups))
    main = ['program arguments']
    if not external:
        main.append('use argument_module')
    main.append('implicit none')
    if external:
        main.append('integer, external :: weighted')
    main.extend('integer :: ' + ','.join(f'a{i}(1)' for i in group) for group in groups)
    main.extend(f'a{i}(1)={i}' for i in range(1, n + 1))
    main.extend([f"print '(i0)', weighted( &\n    {wrapped})", 'end program'])
    fn = [f'integer function weighted( &\n    {wrapped})', 'implicit none']
    prefix = 'integer :: ' if external else 'integer, intent(in) :: '
    fn.extend(prefix + ','.join(f'a{i}(1)' for i in group) for group in groups)
    fn.append('weighted = 0')
    fn.extend(f'weighted = weighted + {i}*a{i}(1)' for i in range(1, n + 1))
    fn.append('end function')
    if external:
        return '\n'.join(main + fn) + '\n'
    return '\n'.join(['module argument_module', 'contains'] + fn + ['end module'] + main) + '\n'

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=45)

    for n, external in [(64, False), (65, False), (65, True), (128, False), (128, True), (129, False)]:
        src = wd / 'test.f90'
        src.write_text(source(n, external))
        g = run(options.gnu, '-std=f2018', '-fcheck=all', src, '-o', wd / 'oracle')
        assert g.returncode == 0, (n, external, g)
        g = run(wd / 'oracle')
        assert g.returncode == 0 and int(g.stdout) == n*(n+1)*(2*n+1)//6, (n, external, g)
        f = run(options.candidate, src)
        if n <= 128:
            assert f.returncode == 0 and f.stdout == g.stdout, (n, external, f)
        else:
            assert f.returncode != 0 and 'argument limit exceeded (128)' in f.stderr, (n, external, f)
        print(f'PASS: {n} {"external" if external else "module"} args', flush=True)
