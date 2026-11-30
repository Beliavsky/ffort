#!/usr/bin/env python3
import argparse
import json
import subprocess
import tempfile
from pathlib import Path

p = argparse.ArgumentParser()
for key in ('candidate', 'gnu', 'report'):
    p.add_argument('--' + key, required=True, type=lambda s: Path(s).resolve())
args = p.parse_args()
root = Path(__file__).resolve().parent
expect = b'4 2 140\n0 2 0\n0 0 0\n3 0 0\n107\n'
rows = []
with tempfile.TemporaryDirectory(prefix='ffort-compound-specification-') as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, timeout=45)
    def check(name, process, okay):
        rows.append({'name': name, 'pass': okay, 'code': process.returncode,
                     'stdout': process.stdout.decode(errors='replace'), 'stderr': process.stderr.decode(errors='replace')})

    flags = ('-std=f2018', '-pedantic-errors', '-Werror=implicit-interface', '-fcheck=all')
    witness = root / 'witness.f90'
    oracle = Path(tmp) / 'oracle'
    o = run(args.gnu, *flags, witness, '-o', oracle)
    check('GNU strict compile', o, o.returncode == 0)
    if o.returncode == 0:
        o = run(oracle)
        check('GNU storage shape transcript', o, o.returncode == 0 and o.stdout == expect)
    o = run(args.candidate, '--check', witness)
    check('FortFront bound and result source', o, o.returncode == 0)
    o = run(args.candidate, witness)
    check('FortFront storage shape transcript', o, o.returncode == 0 and o.stdout == expect)
    for stem, message in (
        ('mixed_axis', b'imported compound matrix bounds require two complete'),
        ('explicit_lower', b'unsupported automatic array bound'),
    ):
        path = root / (stem + '.f90')
        o = run(args.gnu, *flags, '-fsyntax-only', path)
        check('GNU confirms valid outside lane: ' + stem, o, o.returncode == 0)
        o = run(args.candidate, '--check', path)
        check('FortFront preserves scope fence: ' + stem, o,
              o.returncode == 1 and not o.stdout and message in o.stderr.lower())
args.report.write_text(json.dumps(rows, indent=2) + '\n')
passed = sum(row['pass'] for row in rows)
print(f'{passed}/{len(rows)}')
raise SystemExit(passed != len(rows))
