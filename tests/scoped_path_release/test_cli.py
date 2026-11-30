"""Verify owned path cleanup through a local explicit function interface."""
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

    def run(*argv):
        return subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=30)

    for condition in ("coords", "history"):
        case = source.replace("associated(coords)) deallocate", f"associated({condition})) deallocate")
        p.write_text(case, encoding="ascii")
        g = run(args.gnu, "-std=f2018", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", p, "-o", "gnu")
        assert g.returncode == 0, g
        g = run("./gnu")
        f = run(args.candidate, p)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout == "   12.00\n" * 3, f

    for before, after in (
        ("deallocate(coords,history)", "deallocate(coords)"),
        ("deallocate(coords,history)", "deallocate(coords,coords)"),
        ("deallocate(coords,history)", "deallocate(coords,history,stat=ierr)"),
        ("deallocate(coords,history)", "allocate(coords(3),history(2,3))"),
        ("deallocate(coords,history)", "nullify(coords,history)"),
        ("deallocate(coords,history)", "coords(1)=2.0"),
        ("    if (associated(coords)) deallocate(coords,history)",
         "    if (associated(coords)) deallocate(coords,history)\n    call assert_released()"),
    ):
        case = source.replace(before, after, 1)
        if "stat=ierr" in after:
            case = case.replace("    real :: drop_path(size(x))", "    real :: drop_path(size(x))\n    integer :: ierr")
        p.write_text(case, encoding="ascii")
        f = run(args.candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and f.stderr, f

    # Deliberately invalid runtime cases are not sent to GNU. The interpreter
    # must not guess that undefined means null or free an incomplete pair.
    p.write_text(source.replace("    call open_path(3)\n", "", 1), encoding="ascii")
    f = run(args.candidate, p)
    assert f.returncode != 0 and not f.stdout and "association status is undefined" in f.stderr, f
    p.write_text(source.replace("allocate(coords(n),history(2,n))", "allocate(coords(n))"), encoding="ascii")
    f = run(args.candidate, p)
    assert f.returncode != 0 and not f.stdout and "requires both targets allocated" in f.stderr, f
