"""Legacy indexed output vectors with independently checked sum extents."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
src = Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as d:
    work = Path(d)
    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, text=True, timeout=30)

    exe = work/'ref'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
    assert g.returncode == 0, g
    g, f = run(exe), run(args.candidate, src)
    assert f.returncode == g.returncode == 0, (g, f)
    expected = [1,2,3,4,5,-99,-99,4,13,22,15,-99,4,5,3,4,5,-99,-99]
    assert g.stdout.split() == f.stdout.split() == list(map(str,expected)), (g, f)
    print('PASS: vector concatenation, empty input, convolution and untouched tails')
    code=src.read_text()
    for label,modified in [
        ('short', code.replace('c(7)', 'c(4)')),
        ('mutation', code.replace('    c(1:m)=','    a(1)=99d0\n    c(1:m)=')),
    ]:
        x=work/(label+'.f90')
        x.write_text(modified)
        f=run(args.candidate,x)
        assert f.returncode!=0 and not f.stdout,f
        print('PASS:',label)
