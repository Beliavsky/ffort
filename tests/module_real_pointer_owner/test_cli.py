"""Differential checks for rank-one and rank-two module REAL pointer owners."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("owner.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "owner.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    def write(text):
        path.write_text(text, encoding="ascii")

    def verify(text):
        write(text)
        g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert g.returncode == 0, g
        g = run("./gnu")
        check = run(args.candidate, "--check", path)
        assert check.returncode == 0, check
        f = run(args.candidate, path)
        assert g.returncode == f.returncode == 0, (g, f)
        assert g.stdout == f.stdout, (g, f)
        assert f.stdout.split() == ["2.000", "3.000"] * 2, f

    verify(source)
    grouped = source.replace(
        "allocate(coordinates(n))\n        allocate(values(m,n))",
        "allocate(coordinates(n), values(m,n))",
    ).replace("deallocate(coordinates)\n        deallocate(values)", "deallocate(values, coordinates)")
    verify(grouped)
    verify(grouped.replace("implicit none\n    real, pointer", "implicit none\n    real(8), pointer")
        .replace("real, pointer :: values", "real(8), pointer :: values")
        .replace("coordinates(n), values(m,n)", "coordinates(-1:n), values(0:m,-2:n)"))

    static_cases = [
        (source.replace("call clear()\n    call prepare", "coordinates(1)=42.0\n    call clear()\n    call prepare"),
         "module real pointer writes require"),
        (source.replace("call clear()\n    call prepare", "nullify(coordinates)\n    call clear()\n    call prepare"),
         "imported module pointer"),
        (source.replace("coordinates=0.0", "coordinates => values(:,1)"),
         "alias association"),
        (source.replace("allocate(coordinates(n))", "allocate(coordinates(n), coordinates(n))"),
         "repeated object"),
        (source.replace("nullify(coordinates, values)", "nullify(coordinates, coordinates)"),
         "repeated pointer"),
    ]
    for text, diagnostic in static_cases:
        write(text)
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower(), f

    runtime_cases = [
        (source.replace("call clear()\n    call prepare", "call prepare"), "cannot nullify allocated"),
        (source.replace("call clear()\nend program", "call clear()\n    print *, coordinates(1)\nend program"),
         "undefined or disassociated"),
        (source.replace("        values=0.0\n", "").replace("values(3,2),", "values(1,1),")
            .replace("values(3,2)", "values(1,1)"), "uninitialized"),
        (grouped.replace("call prepare(2,3)", "call prepare(750001,1)"), "total array element limit"),
    ]
    for text, diagnostic in runtime_cases:
        write(text)
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower(), f
