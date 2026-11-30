from pathlib import Path
import argparse
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument('--candidate', type=lambda p: Path(p).resolve(), required=True)
p.add_argument('--gnu', type=lambda p: Path(p).resolve(), required=True)
args = p.parse_args()
here = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as d:
    wd = Path(d)
    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    for stem, expected in [
        ('direct_module', 'direct and forwarded ok'),
        ('direct_external', 'external sequence ok'),
        ('character_units', 'character units ok'),
    ]:
        source = here / f'{stem}.f90'
        exe = wd / 'oracle'
        g = run(args.gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', source, '-o', exe)
        assert g.returncode == 0, (stem, g)
        g = run(exe)
        f = run(args.candidate, source)
        assert g.returncode == f.returncode == 0 and f.stdout.strip() == g.stdout.strip() == expected, (stem, g, f)
        print('PASS:', stem, flush=True)

    source = here / 'generic_rank_error.f90'
    g = run(args.gnu, '-std=f2018', '-fsyntax-only', source)
    f = run(args.candidate, '--check', source)
    assert g.returncode != 0 and f.returncode != 0 and 'No matching specific' in f.stderr, (g, f)
    print('PASS: generic cannot use rank mismatch', flush=True)

    source = wd / 'short.f90'
    source.write_text((here / 'character_units.f90').read_text().replace('t(3)', 't(4)', 1))
    f = run(args.candidate, source)
    assert f.returncode == 2 and 'fewer elements' in f.stderr, f
    print('PASS: short character storage rejected at entry', flush=True)
