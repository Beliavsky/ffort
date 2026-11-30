#!/usr/bin/env python3
"""Check named ISO_FORTRAN_ENV ERROR_UNIT routing through the real CLI."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--candidate', type=Path, required=True)
ap.add_argument('--gnu', type=Path, required=True)
ap.add_argument('--report', type=Path)
ap.add_argument('--baseline', type=Path, help='optional 438 executable for pre-existing cursor comparison')
args = ap.parse_args()
candidate = args.candidate.resolve(strict=True)
gnu = args.gnu.resolve(strict=True)
baseline = args.baseline.resolve(strict=True) if args.baseline else None
cases = Path(__file__).parent.resolve() / 'cases'
results = []

def run(cmd, cwd):
    proc = subprocess.run([str(x) for x in cmd], cwd=cwd, stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30)
    return (proc.returncode, proc.stdout.decode('utf8', 'replace').replace('\r\n','\n'),
            proc.stderr.decode('utf8', 'replace').replace('\r\n','\n'))

def verify(name, cwd, options=(), gnu_compare=True, expected_extra_stdout=''):
    src = cases / (name + '.f90')
    checked = run([candidate, '--check', src], cwd)
    actual = run([candidate, *options, src], cwd)
    link = run([gnu, '-std=f2018', '-fcheck=all', src, '-o', cwd/'oracle'], cwd)
    expected = run([cwd/'oracle'], cwd) if link[0] == 0 else link
    if name == 'cursor':
        # GNU appends after this specific TL/nonadvancing sequence. FortFront
        # already preserves the pending record tail, so test that unchanged
        # interpreter behavior on stdout and reproduce it independently on
        # stderr rather than asserting a change to cursor semantics.
        expected_stdout, expected_stderr = 'abBd\n', 'efgR\n'
        if baseline:
            template = src.read_text().splitlines()
            host_import = '    use, intrinsic :: iso_fortran_env, only: output_unit'
            for unit, result in [('output_unit', expected_stdout), ('error_unit', expected_stderr)]:
                old = cwd / (unit + '_reference.f90')
                old.write_text('\n'.join(host_import if 'use,' in line else line.replace(unit, 'output_unit')
                                         for line in template
                                         if not line.lstrip().startswith('write(') or f'write({unit},' in line) + '\n')
                assert run([baseline, old], cwd) == (0, result, ''), unit + ' baseline changed'
        passed = checked == (0, '', '') and actual == (0, expected_stdout, expected_stderr) and expected[0] == 0
    elif gnu_compare:
        passed = checked == (0, '', '') and actual == (
            0, expected[1] + expected_extra_stdout, expected[2]) and expected[0] == 0
    else:
        # For list-directed output, leading blanks differ by processor.
        passed = checked == (0, '', '') and actual[0] == expected[0] == 0 and (
            actual[1].split() == expected[1].split() and actual[2].split() == expected[2].split())
    if name == 'virtual_unit':
        passed &= (cwd/'letters.txt').read_text() == 'virtual\n'
    results.append(dict(case=name, passed=passed, checked=checked, actual=actual, gnu=expected))

for name in ('error_unit', 'cursor', 'renamed', 'module_scope', 'virtual_unit'):
    with tempfile.TemporaryDirectory() as temp:
        cwd = Path(temp)
        if name == 'virtual_unit':
            verify(name, cwd, ('--output-resource','letters.txt','--show-output','letters.txt'),
                   expected_extra_stdout='virtual\n')
        else:
            verify(name, cwd, gnu_compare=(name != 'renamed'))

for name, status in [('untrusted_number', 2), ('pure', 1), ('duplicate', 1)]:
    with tempfile.TemporaryDirectory() as temp:
        cwd = Path(temp)
        actual = run([candidate, cases / (name + '.f90')], cwd)
        passed = actual[0] == status and not actual[1] and 'must-not-emit' not in actual[2]
        results.append(dict(case=name, passed=passed, actual=actual))

for row in results:
    print(json.dumps(row, sort_keys=True))
if args.report:
    args.report.write_text(json.dumps(results, indent=2) + '\n')
raise SystemExit(not all(row['passed'] for row in results))
