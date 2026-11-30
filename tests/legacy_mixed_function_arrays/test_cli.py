"""Whole-array calls to read-only unannotated legacy REAL(8) functions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
suite = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as d:
    work = Path(d)
    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, text=True, timeout=30)

    for name, expected in [('case.f90', '290'), ('rank3.f90', '870')]:
        src = suite / name
        exe = work / 'ref'
        g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
        assert g.returncode == 0, g
        g, f = run(exe), run(args.candidate, src)
        assert f.returncode == g.returncode == 0, (g, f)
        assert g.stdout.strip() == f.stdout.strip() == expected, (g, f)
        print('PASS:', name)

    code = (suite / 'case.f90').read_text()
    for label,line in [('extent','m=1'),('vector','x(1)=0d0'),('matrix','a(1,1)=0d0')]:
        regen = work / (label+'.f90')
        regen.write_text(code.replace('    bilinear=','    '+line+'\n    bilinear='))
        f = run(args.candidate, '--check', regen)
        assert f.returncode != 0 and not f.stdout, f
        print('PASS: rejects', label, 'write')
