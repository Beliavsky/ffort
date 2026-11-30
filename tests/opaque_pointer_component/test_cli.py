"""Authored differential (no NR code execution)."""
from pathlib import Path
import subprocess
import argparse
import tempfile

here = Path(__file__).resolve().parent
parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
ffort=str(Path(args.candidate).resolve())
gnu=str(Path(args.gnu).resolve())
tests = {'positive':None,'instance':'declaration-only','initialized':'no initializer',
         'rank2':'expected )'}
for name, error in tests.items():
    src = here / f'{name}.f90'
    with tempfile.TemporaryDirectory(prefix='qa-') as d:
        exe = str(Path(d) / 'gnu')
        subprocess.run([gnu, '-std=f2018', '-pedantic-errors', '-fcheck=all', src, '-o', exe],
                       cwd=d, check=True)
        expected = subprocess.check_output([exe], cwd=d)
        got = subprocess.run([ffort, src], cwd=d, capture_output=True)
        if error is None:
            assert got.returncode == 0 and got.stdout == expected, (name, got)
        else:
            assert got.returncode != 0 and not got.stdout and error in got.stderr.decode().lower(), (name, got)
        print(name, 'PASS', repr(expected.decode()) if error is None else got.stderr.decode().strip())
