"""Check single-loop list-directed row and column input through the CLI."""
import argparse
from pathlib import Path
import subprocess
import tempfile

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("--candidate", type=Path, required=True)
cli.add_argument("--gnu", type=Path, required=True)
args = cli.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    src, data, exe = (wd / f for f in ("example.f90", "test.dat", "reference.exe"))

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert built.returncode == 0, built
    for records, expected in (
        ("2 4 3 3\n11,12,13\n21,,23\n3*40 / 999\n77\n",
         [11,21,-1,12,-1,-1,13,23,-1,40,40,40]),
        ("2 12345 0 0\n48\n49\n99\n77\n", [-1]*12),
    ):
        data.write_text(records)
        f, g = run(ff, "--resource", f"test.dat={data}", src), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f,g)
        assert list(map(int, f.stdout.split())) == expected, f
    for records in ("2 5 3 3\n11 12 13\n21 22 23\n44 45 46\n77\n",
                    "2 4 5 3\n11 12 13\n21 22 23\n44 45 46\n77\n",
                    "4 4 3 3\n11 12 13\n21 22 23\n31 32 33\n41 42 43\n44 45 46\n77\n"):
        data.write_text(records)
        bad = run(ff, "--resource", f"test.dat={data}", src)
        assert bad.returncode == 2 and "out of bounds" in bad.stderr and not bad.stdout, bad
    for replacement in ("matrix(j,j)", "matrix(stat,j)", "matrix(i+0,j)"):
        src.write_text(source.replace("matrix(i,j)", replacement))
        bad = run(ff, "--check", src)
        assert bad.returncode == 1 and "Backtrace" not in bad.stderr, bad
print("PASS READ of matrix lines, axis order, loop variables, nulls, zero trips and bounds")
