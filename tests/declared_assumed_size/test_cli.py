"""CLI checks for declared assumed-size read-only arrays and CLASS(*) diagnostics."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
src = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, text=True, capture_output=True, timeout=30)

    def compare(name, expected):
        path = src / name
        exe = Path(tmp) / 'reference'
        g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', path, '-o', exe)
        assert g.returncode == 0, g
        reference = run(exe)
        actual = run(args.candidate, path)
        assert reference.returncode == actual.returncode == 0, (reference, actual)
        assert actual.stdout.split() == reference.stdout.split() == expected, (reference, actual)
        print('PASS:', name)

    compare('next_assumed_size_output.f90', ['total', '8'])
    compare('sections.f90', ['12', '16', '0', '17', '28'])
    compare('intent_in.f90', ['3', '18'])
    compare('pure_forward_solve.f90', ['1', '2', '3'])
    compare('integer_matrix_function.f90', ['4'])
    for name, diagnostic, mode in [
        ('class_star.f90', 'CLASS(*) is unsupported: unlimited polymorphism', ['--check']),
        ('no_upper_bound.f90', 'requires an explicit upper bound', ['--check']),
        ('reject_mutation.f90', 'without INTENT requires verified read-only use', ['--check']),
        ('out_of_bounds.f90', 'section subscript out of bounds', []),
        ('gather_out_of_bounds.f90', 'out of bounds', []),
        ('whole_array.f90', 'scalar indices or bounded rank-one sections', ['--check']),
    ]:
        r = run(args.candidate, *mode, src / name)
        assert r.returncode != 0 and not r.stdout and diagnostic in r.stderr, r
        print('PASS:', name)
