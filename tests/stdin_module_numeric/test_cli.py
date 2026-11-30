"""Default list READ directly associated module integers and local scalars."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    p = Path(cwd, "witness.f90")

    def run(*argv, data=None):
        return subprocess.run(argv, cwd=cwd, input=data, capture_output=True, text=True, timeout=30)

    for kind in ("integer(8)", "integer"):
        case = source.replace("integer(8)",kind)
        p.write_text(case, encoding="ascii")
        g = run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu")
        assert g.returncode == 0, g
        num = "3000000000" if kind == "integer(8)" else "-35"
        for rows in ("", f", {num}, 5.125\n", f"2 {num} 999\n"):
            data=f"4 1.25 {num} -0.5\n"+rows
            g = run("./gnu", data=data)
            f = run(args.candidate, p, data=data)
            assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
            assert g.stdout.split()[:4] == ["4",num,"-0.500","1.250"], g
        f = run(args.candidate, p, data="not-an-integer 1.25 0 0.0\n")
        assert f.returncode != 0 and "ERROR STOP: first READ failed" in f.stderr, f

    for before, after in (
        ("    integer :: m", "    integer, parameter :: m=0"),
        ("m,scale,n,c2", "m,scale,m,c2"),
        ("use grid_input\n", "use grid_input, only: m,n,c2,show_grid\n"),
        ("iostat=ios", "iostat=m"),
    ):
        p.write_text(source.replace(before,after,1), encoding="ascii")
        f = run(args.candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and f.stderr, f
