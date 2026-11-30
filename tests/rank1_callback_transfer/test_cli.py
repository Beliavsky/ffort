"""Transfer a verified array callback without allowing the scalar callback lane."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name('fixture.f90').read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    src, exe = wd / 'fixture.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    compiled = run(gnu, '-std=f2018', '-fcheck=all', src, '-o', exe)
    assert compiled.returncode == 0, compiled
    actual, want = run(ff, src), run(exe)
    assert actual.returncode == want.returncode == 0 and actual.stdout == want.stdout, (actual, want)
    assert actual.stdout.split() == ['2.00', '1.00', '-2.00', '3.00']
    for modified in [
        source.replace('    transform =', "    print *, 'side effect'\n    transform ="),
        source.replace('call relay(input,transform)', 'call relay(input,(transform))'),
        source.replace('    print \'(f8.2)\', sum(x)', '    call func(x)'),
    ]:
        src.write_text(modified)
        actual = run(ff, '--check', src)
        assert actual.returncode != 0 and 'Backtrace' not in actual.stderr, actual
print('PASS bare MAIN vector callback transfer with guarded effects and scalar call rejection')
