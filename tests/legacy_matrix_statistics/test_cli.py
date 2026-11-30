"""Verify standalone matrix statistics, borrowed sections and scalar copy-back."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = Path(__file__).with_name("statistics.f90").resolve()


def run(cmd, **kw):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=60, **kw)


def check_output(proc):
    assert proc.returncode == 0, proc
    values, notice = proc.stdout.strip().splitlines()
    assert notice.strip() == "statistics passed", proc
    return list(map(float, values.split()))


with tempfile.TemporaryDirectory() as tmp:
    exe = str(Path(tmp) / "reference")
    result = run([args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", exe], cwd=tmp)
    assert result.returncode == 0, result
    want = check_output(run([exe], cwd=tmp))
    got = check_output(run([args.candidate, str(source)], cwd=tmp))
    assert len(want) == len(got) == 11, (want, got)
    assert all(math.isclose(x, y, rel_tol=1e-13, abs_tol=1e-13) for x, y in zip(want, got)), (want, got)
    original = source.read_text()
    actual = "a(1:m,j), stds(j)"
    assert actual in original
    for name, replacement in [
        ("expression", "a(1:m,j), (stds(j))"),
        ("wrong_owner", "a(1:m,j), a(1,j)"),
        ("bounds", "a(1:m,j), stds(j+n)"),
        ("short_section", "a(1:m-1,j), stds(j)"),
    ]:
        path = Path(tmp) / (name + ".f90")
        path.write_text(original.replace(actual, replacement, 1))
        res = run([args.candidate, str(path)], cwd=tmp)
        assert res.returncode != 0 and "statistics passed" not in res.stdout, res
        if name == "bounds":
            assert "bounds" in (res.stdout + res.stderr).lower(), res
        if name == "short_section":
            assert "section selects fewer elements" in res.stdout + res.stderr, res

    # A body that modifies the matrix slice cannot use the checked read slot.
    path = Path(tmp) / "writes_input.f90"
    path.write_text(original.replace("    std = 0.0D+00", "    a(1) = 1d0\n    std = 0.0D+00", 1))
    res = run([args.candidate, "--check", str(path)], cwd=tmp)
    assert res.returncode != 0, res
