"""Verify numeric allocatable and scalar field association by ownership."""
import argparse
import subprocess
import tempfile
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
entry = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)
    case = Path(tmp, "case.f90")
    case.write_text(entry)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", case, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, case)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert g.stdout.split() == ["-1", "0", "10", "20", "2", "3", "1.50", "2.50", "4.00", "F", "F"], g
    for old, new in [
        ("type(results), intent(inout) :: r", "type(results), intent(in) :: r"),
        ("call calculate(r%idx,r%coeff,r%sse,op)", "call calculate((r%idx),r%coeff,r%sse,op)"),
        ("call calculate(r%idx,r%coeff,r%sse,op)", "call calculate(r%idx(1:),r%coeff,r%sse,op)"),
    ]:
        case.write_text(entry.replace(old, new, 1))
        f = run(args.candidate, "--check", case)
        assert f.returncode != 0, (old, new, f)
    aliased = entry.replace("contains\n  subroutine", """contains
  subroutine overlap(x,y)
    integer, allocatable, intent(inout) :: x(:), y(:)
    if (allocated(x)) deallocate(x)
  end subroutine
  subroutine""", 1)
    aliased = aliased.replace("  call relay(r,1)", "  call overlap(r%idx,r%idx)")
    case.write_text(aliased)
    f = run(args.candidate, case)
    assert f.returncode != 0 and "overlapping" in f.stderr, f
