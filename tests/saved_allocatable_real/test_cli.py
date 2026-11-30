"""Saved allocatable storage lives across calls, within the execution budget."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd / "case.f90", wd / "ref.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    f.write_text(case)
    build = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert build.returncode == 0, build
    got, expected = run(ff, f), run(exe)
    assert got.returncode == expected.returncode == 0, (got, expected)
    assert got.stdout.split() == expected.stdout.split() == ["6", "6", "9", "0", "0", "-1", "4"]
    for attr, dim in ((", target", ":"), ("", ":,:,:")):
        f.write_text(case.replace("allocatable, save :: cache(:)", f"allocatable, save{attr} :: cache({dim})"))
        bad = run(ff, "--check", f)
        assert bad.returncode in (1, 2) and "Backtrace" not in bad.stderr, bad

    # One execution-wide pool must cover separately declared persistent arrays.
    # The two objects are never local to the same invocation.
    for line, diagnostic in (
        ("allocate(b(300001))", "during ALLOCATE"),
        ("b = spread(0.0,1,300001)", "during allocatable assignment"),
    ):
        src = f"""
module shared_data
    implicit none
    real, allocatable :: a(:)
end module
module retained_data
    implicit none
contains
    subroutine fill()
        real, allocatable, save :: b(:)
        {line}
    end subroutine
end module
program test_budget
    use shared_data, only: a
    use retained_data, only: fill
    implicit none
    allocate(a(700000))
    call fill()
end program
"""
        f.write_text(src)
        bad = run(ff, "--max-steps", "10000000", f)
        assert bad.returncode in (1, 2) and diagnostic in bad.stderr and "Backtrace" not in bad.stderr, bad
    # Resize through an allocatable dummy: the callee's local budget fits,
    # but publication must apply the combined persistent-owner budget.
    f.write_text("""
module accum
    implicit none
    real, allocatable :: shared(:)
contains
    subroutine alloc_work(b)
        real, allocatable, intent(out) :: b(:)
        allocate(b(300001))
    end subroutine
    subroutine retain()
        real, allocatable, save :: cache(:)
        call alloc_work(cache)
        print '(i6)',size(cache)
    end subroutine
end module
program test_copyout
    use accum
    implicit none
    allocate(shared(700000))
    call retain()
end program
""")
    limited = run(ff, f)
    assert limited.returncode == 2 and "persistent total array element limit" in limited.stderr, limited
    f.write_text(f.read_text().replace("700000", "699999"))
    valid = run(ff, f)
    assert valid.returncode == 0 and valid.stdout.split() == ["300001"], valid
    f.write_text("""
module tables
    implicit none
    real, allocatable :: shared(:)
contains
    subroutine replace_two(add,remove)
        real, allocatable, intent(out) :: add(:),remove(:)
        allocate(add(350000))
    end subroutine
    subroutine proceed()
        real, allocatable, save :: cache(:)
        allocate(cache(100000))
        call replace_two(cache,shared)
        if (allocated(shared)) error stop 1
        print '(i6)',size(cache)
    end subroutine
end module
program test_replacements
    use tables
    implicit none
    allocate(shared(650001))
    call proceed()
end program
""")
    # Replacing the first array alone would go over budget by one cell.
    # The second OUT argument releases its backing on the same commit.
    valid = run(ff, f)
    assert valid.returncode == 0 and valid.stdout.split() == ["350000"], valid
print("PASS persistent REAL allocation, zero extent, lower bounds, and aggregate storage checks")
