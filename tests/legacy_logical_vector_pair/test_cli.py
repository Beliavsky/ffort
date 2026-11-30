"""Default-LOGICAL predicates over read-only REAL(8) vectors."""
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
    assert g.stdout.split() == f.stdout.split() == ['T','F','T'], (g, f)
    print('PASS: equal prefix, unequal full input, and empty predicate')
    code = src.read_text()
    for name,line in [('mutate','b(1)=0d0'),('print','print *, n')]:
        alt=work/(name+'.f90')
        alt.write_text(code.replace('    same_prefix=','    '+line+'\n    same_prefix='))
        f=run(args.candidate,'--check',alt)
        assert f.returncode!=0 and not f.stdout,f
        print('PASS: rejects',name)
