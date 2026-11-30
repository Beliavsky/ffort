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
        ordinary.replace('if (present(workspace))', 'if (.not. present(workspace))'),
        ordinary.replace('    scratch = x', '    shift = shift + 1.0\n    scratch = x'),
        ordinary.replace('    scratch = x', '    print *, x\n    scratch = x'),
        ordinary.replace('middle = leaf(x)', 'middle = leaf(x, middle)'),
    ), start=1):
        funcs.write_text(mutation)
        failed = run(ff, '--check', *sources)
        assert failed.returncode != 0 and 'Backtrace' not in failed.stderr, (n, failed)

    funcs.write_text(ordinary)
    helper = wd / 'helper-api.f90'
    decl = helper.read_text()
    for n, mutation in enumerate((
        decl.replace("            stop 'bad values'", '            return'),
        decl.replace('        if (.not. ok)', '        hidden = hidden + 1\n        if (.not. ok)'),
    ), start=1):
        helper.write_text(mutation)
        failed = run(ff, '--check', *sources)
        assert failed.returncode != 0 and 'Backtrace' not in failed.stderr, (n, failed)
