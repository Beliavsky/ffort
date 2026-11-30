"""Contiguous module-owned INTEGER POINTER sections get values-only INOUT copyback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as wd:
    path = Path(wd, "slice.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=45)

    def verify(text, expected):
        path.write_text(text, encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
        assert built.returncode == 0, built
        g, f = run("./reference"), run(args.candidate, path)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout.split() == expected.split(), f

    verify(source, "10 10 20 34 46 50 60")
    verify(source.replace("saved(1:n)", "saved(0:n-1:1)"), "10 10 24 36 40 50 60")
    verify(source.replace("integer :: work(2)", "integer :: work(0)")
                 .replace("    work=[3,5]\n", "").replace("    k=2", "    k=0"),
           "0 10 20 30 40 50 60")

    released = (
        source.replace("ready, initialize, saved, update", "ready, initialize, saved, update, release")
        .replace("    subroutine update_scalar", "    subroutine release()\n"
                 "        deallocate(saved)\n    end subroutine\n    subroutine update_scalar", 1)
        .replace("    call update(work", "    call release()\n    call update(work", 1)
    )
    borrowed = (
        source.replace("integer, pointer, save :: saved(:)", "integer, pointer, save :: saved(:), matrix(:,:)")
        .replace("        allocate(saved(-1:4))", "        allocate(matrix(6,1))\n        saved=>matrix(:,1)")
    )
    for invalid, diagnosis in (
        (released, "pointer"),
        (borrowed, "pointer"),
        (source.replace("update(work,saved(1:n))", "update(saved(1:n),saved(1:n))"), "overlap"),
        (source.replace("saved(1:n)", "saved(1:n:2)"), "POINTER"),
        (source.replace("    if (ready==0) call initialize()\n", ""), "POINTER"),
        (source.replace("    k=2", "    k=10"), "out of bounds"),
        (source.replace("    b=b+a\n    end subroutine\nend module",
                        "    b=b+a\n    saved=0\n    end subroutine\nend module"), "also referenced"),
    ):
        path.write_text(invalid, encoding="ascii")
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnosis.lower() in f.stderr.lower() and not f.stdout, f
