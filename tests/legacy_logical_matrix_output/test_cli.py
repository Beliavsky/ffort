#!/usr/bin/env python3
"""Check the bounded omitted-INTENT LOGICAL matrix predicate through ffort."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--candidate', type=Path, required=True)
parser.add_argument('--gnu', type=Path, required=True)
args = parser.parse_args()
ffort = args.candidate.resolve(strict=True)
gnu = args.gnu.resolve(strict=True)
source = Path(__file__).with_name('case.f90').read_text()

def run(cwd, *argv):
    p = subprocess.run([str(a) for a in argv], cwd=cwd, capture_output=True, text=True, timeout=30)
    return p.returncode, p.stdout, p.stderr

cases = [
    ('fresh_and_overwritten', source, 'T\nF\n', 'gnu_pass'),
    ('scalar_literal_actual', source.replace('call predicate(m,n,a,flag)', 'call predicate(m,n,a,.false.)'),
     None, 'gnu_extension'),
    ('matrix_mutation_rejected', source.replace('    flag=all(', '    a(1,1)=0.0d0\n    flag=all('),
     None, 'gnu_pass'),
    ('conditional_store_rejected', source.replace('    flag=all(', '    if(m>1) flag=all('),
     None, 'gnu_pass'),
]
n = 0
for name, body, output, oracle in cases:
    with tempfile.TemporaryDirectory() as work:
        wd = Path(work)
        src = wd/'test.f90'
        src.write_text(body)
        got_check = run(wd, ffort, '--check', src)
        expected = (0, '', '')
        if output is not None:
            built = run(wd, gnu, '-std=f2018', '-fcheck=all', src, '-o', wd/'gnu')
            assert built == expected, built
            assert run(wd, wd/'gnu') == (0, output, '')
            assert got_check == expected, got_check
            assert run(wd, ffort, src) == (0, output, '')
        else:
            # GNU does not diagnose a nondefinable actual through every
            # implicit interface, so never execute that negative case.
            if oracle == 'gnu_pass':
                assert run(wd, gnu, '-std=f2018', '-fsyntax-only', src) == expected
            assert got_check[0] == 1 and not got_check[1] and got_check[2], got_check
        n += 1
        print(name, 'PASS')
print(f'{n}/{len(cases)}')
