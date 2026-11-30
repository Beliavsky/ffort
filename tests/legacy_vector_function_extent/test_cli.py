"""A dynamically bounded legacy REAL(8) vector function with inferred read-only formals."""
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

    exe = work / 'ref'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
    assert g.returncode == 0, g
    g, f = run(exe), run(args.candidate, src)
    assert f.returncode == g.returncode == 0, (g, f)
    assert g.stdout.split() == f.stdout.split() == ['7','T'], (g, f)
    print('PASS: maximum absolute value on a rebased prefix and an empty vector')
    code = src.read_text()
    for label,old,new in [
        ('short', 'amplitude(4,data)', 'amplitude(6,data)'),
        ('write', '    amplitude=maxval', '    a(1)=0d0\n    amplitude=maxval'),
    ]:
        path = work/(label+'.f90')
        path.write_text(code.replace(old,new))
        f = run(args.candidate, path)
        assert f.returncode!=0 and not f.stdout, f
        print('PASS:',label)
