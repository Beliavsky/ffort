"""Check bounded MAX/MIN selectors for scalar fills of fixed saved vectors."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name('case.f90').read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'reference.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=35)

    case.write_text(source)
    built = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
    assert built.returncode == 0, built
    actual, expected = run(ff, case), run(exe)
    assert actual.returncode == expected.returncode == 0 and actual.stdout == expected.stdout, (actual, expected)
    assert list(map(float, actual.stdout.split())) == [1,1,1,0,0,1,2,2,2,2]

    for changed in (
        source.replace('a(1:max(n,previous)) = 1.0','a(1:max(n,previous)) = sum(a)'),
        source.replace('a(1:max(n,previous))','a(1:max(n,previous):2)'),
    ):
        case.write_text(changed)
        rejected = run(ff, '--check', case)
        assert rejected.returncode != 0 and 'Backtrace' not in rejected.stderr, rejected

    case.write_text(source.replace('previous = 3','previous = 6'))
    rejected = run(ff, case)
    assert rejected.returncode != 0 and not rejected.stdout and 'bound' in rejected.stderr.lower(), rejected
