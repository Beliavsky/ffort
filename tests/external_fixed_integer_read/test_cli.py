"""Advancing fixed-field integer transfer through an authorized virtual file."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as dirname:
    root = Path(dirname)
    path, data, exe = (root / n for n in ("case.f90", "example.dat", "gnu-output.exe"))
    path.write_text(source)
    data.write_bytes(b" 2-15  4294967297\r\n 3bad           4\r\n12031-3\r\n")

    def run(*argv):
        return subprocess.run(argv, cwd=root, capture_output=True, text=True, timeout=30)

    c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, "--resource", f"example.dat={data}", path), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
    assert f.stdout.splitlines() == ["2 -15 4294967297", "bad field", "12 31 -3", "end of file"], f

    for old, new in (
        ("(i2, I3, i12)", "(i2, I3, i0)"),
        ("(i2, I3, i12)", "(i2, I3, i65)"),
        ("(i2, I3, i12)", "(i2, I3, a12)"),
        ("(i2, I3, i12)", "(i2, I3, /, i12)"),
        ("(i2, I3, i12)", "(i2, I3, i12,)"),
        ("(i2, I3, i12)", "(i2,2i3)"),
        ("(i2, I3, i12)", "(i2,i3)"),
        ("month, day, year\n    if", "month, month, year\n    if"),
        ("month, day, year\n    if", "month, ios, year\n    if"),
        ("month, day, year\n    if", "month, (day), year\n    if"),
    ):
        path.write_text(source.replace(old, new, 1))
        result = run(ff, "--check", path)
        assert result.returncode == 1, (old, new, result)
print("PASS Iw fields, mixed integer kinds, signed input, CRLF, short-record padding, IOSTAT and malformed-format guards")
