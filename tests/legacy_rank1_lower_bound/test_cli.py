"""Check signed literal lower bounds on an unannotated explicit-rank-one dummy."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', required=True, type=lambda s: Path(s).resolve())
p.add_argument('--gnu', required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
fixture = Path(__file__).resolve().with_name('case.f90')
with tempfile.TemporaryDirectory() as d:
    wd = Path(d)

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    def compare(src, expected):
        exe = wd / 'ref'
        ref = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe)
        assert ref.returncode == 0, ref
        ref, got = run(exe), run(args.candidate, src)
        assert ref.returncode == got.returncode == 0, (ref, got)
        assert ref.stdout.split() == got.stdout.split() == expected, (ref, got)
        print('PASS:', src.name)

    compare(fixture, ['11', '-1', '-1', '29', '-1'])
    signed = wd / 'signed.f90'
    signed.write_text(fixture.read_text().replace('b(0:n)', 'b(-2:1)')
                      .replace('b(0)=', 'b(-2)=').replace('b(n)=', 'b(1)='))
    compare(signed, ['11', '-1', '-1', '29', '-1'])
    short = wd / 'short.f90'
    short.write_text(fixture.read_text().replace('a(3),b(5)', 'a(3),b(3)'))
    got = run(args.candidate, short)
    assert got.returncode != 0 and 'fewer elements' in got.stderr, got
    print('PASS: short actual fails instead of writing beyond its storage')
