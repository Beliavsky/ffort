"""An unused inline vector callback declaration does not grant invocation."""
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
    assert actual.returncode == want.returncode == 0 and actual.stdout == want.stdout == ' 42\n', (actual, want)
    for modified, diagnostic in [
        (source.replace('size(y)', '3'), 'Inline FUNCTION requires one read-only REAL(:)'),
        (source.replace('intent(in) :: y', 'intent(inout) :: y'), 'Inline FUNCTION requires one read-only REAL(:)'),
        (source.replace('answer=sum(x)', 'answer=sum(func(x))'), 'callback'),
    ]:
        src.write_text(modified)
        actual = run(ff, '--check', src)
        assert actual.returncode == 1 and diagnostic.lower() in actual.stderr.lower() and 'Backtrace' not in actual.stderr, actual
print('PASS exact standalone inline callback declarations, with invocation and shape mismatches rejected')
