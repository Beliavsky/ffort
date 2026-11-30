"""Check the actual array result from two changing callback target handles."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
sources = [Path(__file__).with_name(n+'.f90') for n in ('relay-api', 'relay', 'callbacks', 'driver')]
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    exe = wd / 'gnu.exe'
    src = [wd / f.name for f in sources]
    for dest, file in zip(src, sources):
        dest.write_text(file.read_text())

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    built = run(gnu, '-std=f2018', '-fcheck=all', *src, '-o', exe)
    assert built.returncode == 0, built
    actual, want = run(ff, *src), run(exe)
    assert actual.returncode == want.returncode == 0 and actual.stdout == want.stdout, (actual, want)
    assert actual.stdout.split() == ['7.00', '3.00', '6.00', '-1.00', '-5.00', '-2.00', '9.00', '6.00', '-1.00', '-4.00']

    later = wd / 'later-module.f90'
    later.write_text('module later_module\n    implicit none\n    integer, parameter :: n = 7\nend module\n')
    shuffled = src[:2] + [later] + src[2:]
    built = run(gnu, '-std=f2018', '-fcheck=all', *shuffled, '-o', exe)
    assert built.returncode == 0, built
    across_module, reference = run(ff, *shuffled), run(exe)
    assert across_module.returncode == reference.returncode == 0, (across_module, reference)
    assert across_module.stdout == reference.stdout == want.stdout, (across_module, reference)

    relay, callback = src[1].read_text(), src[2].read_text()
    for changed in [
        relay.replace('callback(input(:))', 'callback(input(2:))'),
        relay.replace('callback(input(:))', '2.0*callback(input(:))'),
    ]:
        src[1].write_text(changed)
        actual = run(ff, '--check', *src)
        assert actual.returncode == 1 and 'Backtrace' not in actual.stderr, actual
    src[1].write_text(relay)
    src[2].write_text(callback.replace('    plus_sum =', '    plus_sum(1) = x(1)\n    return\n    plus_sum ='))
    actual = run(ff, '--check', *src)
    assert actual.returncode == 1 and 'Backtrace' not in actual.stderr, actual
print('PASS rank-one callback dispatch with alternating targets, changed extents and effect guards')
