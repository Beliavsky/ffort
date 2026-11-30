"""Dimensioned private local scratch arrays in a read-only external function."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
src = Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as root:
    wd = Path(root)

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    binary = wd / 'oracle'
    g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', binary)
    assert g.returncode == 0, g
    expected, actual = run(binary), run(args.candidate, src)
    assert expected.returncode == actual.returncode == 0, (expected, actual)
    assert expected.stdout.split() == actual.stdout.split() == ['91'], (expected, actual)
    print('PASS: two scratch ranks and a Gram matrix reduction')
    for label, statement in [('leading_dimension', 'm=1'), ('input_matrix', 'a(1,1)=0d0')]:
        test = wd / (label + '.f90')
        test.write_text(src.read_text().replace('    gram=matmul', f'    {statement}\n    gram=matmul'))
        actual = run(args.candidate, '--check', test)
        assert actual.returncode == 1 and not actual.stdout, actual
        print('PASS: rejects a mutation of the', label.replace('_',' '))
