"""Distinguish a bare-USE generic from the similarly named intrinsic."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--candidate', required=True, type=Path)
p.add_argument('--gnu', required=True, type=Path)
args = p.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
fixture = Path(__file__).resolve().parent
source = (fixture / 'case.f90').read_text()
specific = fixture / 'specific.f90'

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    case, exe = wd / 'case.f90', wd / 'gnu.exe'

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, capture_output=True, text=True, timeout=30)

    def agrees(program, files, expected):
        case.write_text(program)
        result = run(gnu, '-std=f2018', '-fcheck=all', case, *files, '-o', exe)
        assert result.returncode == 0, result
        got, want = run(ff, case, *files), run(exe)
        assert got.returncode == want.returncode == 0, (got, want)
        assert got.stdout == want.stdout, (got, want)
        vals = list(map(float, got.stdout.split()))
        assert len(vals) == len(expected)
        assert all(abs(actual - target) < 4e-8 for actual, target in zip(vals, expected)), vals

    agrees(source, [specific], [1.25, 1.5, 1.75])
    agrees(source.replace('    use erf_api\n', ''), [],
           [0.5 * (1 + math.erf(x)) for x in (-0.5, 0, 0.5)])

    case.write_text(source)
    missing_gnu = run(gnu, '-std=f2018', '-fcheck=all', case, '-o', exe)
    assert missing_gnu.returncode != 0 and 'shifted_values' in missing_gnu.stderr, missing_gnu
    missing = run(ff, '--check', case)
    assert missing.returncode != 0, missing
    assert 'No supported bundled implementation for bare USE module INTERFACE: erf' in missing.stderr, missing

    mixed = source.replace('    interface erf', '    real :: module_state\n    interface erf', 1)
    case.write_text(mixed)
    blocked = run(ff, '--check', case, specific)
    assert blocked.returncode != 0 and 'directly declared constants or interface-only module' in blocked.stderr, blocked

    second_api = source[:source.index('module wrapper_api')].replace('erf_api', 'other_api').replace(
        'shifted_values', 'other_shift')
    case.write_text(second_api + source.replace('    use erf_api\n', '    use erf_api\n    use other_api\n'))
    ambiguous = run(ff, '--check', case, specific)
    assert ambiguous.returncode != 0 and 'conflicting procedure USE-associated' in ambiguous.stderr, ambiguous
