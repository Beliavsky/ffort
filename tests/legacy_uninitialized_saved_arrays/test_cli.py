"""Compare persistence of initially undefined fixed arrays with gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
s = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    f = Path(tmp) / "case.f90"
    exe = Path(tmp) / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=35)

    f.write_text(s)
    g = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert g.returncode == 0, g
    r, g = run(ff, f), run(exe)
    assert r.returncode == g.returncode == 0 and r.stdout == g.stdout, (r, g)
    assert r.stdout.split() == ["4.0", "4.0", "7", "7"], r

    callers, subroutine_body = s.rsplit("\nsubroutine cached_cells(", 1)
    module_source = (
        "module state_owner\n    implicit none\ncontains\nsubroutine cached_cells("
        + subroutine_body
        + "end module\n"
        + callers.replace("program saved_state\n", "program saved_state\n    use state_owner, only: cached_cells\n", 1)
    )
    f.write_text(module_source)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    module_run, module_ref = run(ff, f), run(exe)
    assert module_run.returncode == module_ref.returncode == 0 and module_run.stdout == module_ref.stdout == g.stdout, (
        module_run, module_ref
    )

    # SAVE does not make unwritten elements defined.
    for bad in (
        s.replace("a = cached(4)", "a = cached(0)"),
        s.replace("call cached_cells(7, i)", "call cached_cells(0, i)"),
        s.replace("cached = table(0)", "cached = table(1)"),
    ):
        f.write_text(bad)
        r = run(ff, f)
        assert r.returncode != 0 and any(x in r.stderr.lower() for x in ("undefined", "uninitialized")), r

    for bad in (
        s.replace("table(0:maxn*scale-1)", "table(0:n)"),
        s.replace("real, save :: table", "real, save, target :: table"),
    ):
        f.write_text(bad)
        r = run(ff, "--check", f)
        assert r.returncode != 0 and "Backtrace" not in r.stderr, r
print("PASS SAVE lifetime, individual undefined cells, constant bounds and owner guard")
