"""Check transitive named helper effects before transferring an array callback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
fixtures = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    order = ['relay-api.f90', 'relay.f90', 'helper-api.f90', 'functions.f90', 'driver.f90']
    sources = [wd / name for name in order]
    for file in sources:
        file.write_text((fixtures / file.name).read_text())

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    exe = wd / 'reference.exe'
    built = run(gnu, '-std=f2018', '-fcheck=all', *sources, '-o', exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, *sources), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
    assert actual.stdout.split() == ['1.25', '1.50', '1.75']

    funcs = wd / 'functions.f90'
    ordinary = funcs.read_text()
    for n, mutation in enumerate((
        ordinary.replace('    shifted = x + 2.0', '    print *, x\n    shifted = x + 2.0'),
        ordinary.replace('    shifted = x + 2.0', '    shifted(1) = x(1) + 2.0'),
        ordinary.replace('    shifted = x + 2.0', '    real, save :: captured = 2.0\n    captured = captured + 1.0\n    shifted = x + captured'),
        ordinary.replace('function shifted(x)\n', 'function shifted(x)\n    use helper_api, only: erf\n', 1)
                .replace('    shifted = x + 2.0', '    shifted = erf(x)'),
    ), start=1):
        funcs.write_text(mutation)
        failed = run(ff, '--check', *sources)
        assert failed.returncode != 0 and 'Backtrace' not in failed.stderr, (n, failed)
