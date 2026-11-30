"""Check unbound CHARACTER, OPTIONAL, TARGET, and POINTER declarations."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    f = Path(tmp) / "case.f90"
    ref = Path(tmp) / "reference"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, timeout=40)

    f.write_text(source)
    build = run(a.gnu.resolve(), "-std=f2018", "-fcheck=all", f, "-o", ref)
    assert build.returncode == 0, build
    g, candidate = run(ref), run(a.candidate.resolve(), f)
    assert not g.returncode and not candidate.returncode and candidate.stdout == g.stdout, (g, candidate)
    for old, new in [
        ("dimension(:,:), pointer", "dimension(1,1), pointer"),
        ("dimension(:,:), pointer", "dimension(:,:), pointer, target"),
        ("optional :: label", "optional, optional :: label"),
        ("len=12", "len=65537"),
        ("logical :: check", "character(*), optional :: check"),
    ]:
        f.write_text(source.replace(old, new, 1))
        candidate = run(a.candidate.resolve(), "--check", f)
        assert candidate.returncode, (old, new, candidate)
    text = """module generic_names
    interface erfc
        function external_erfc(x)
            integer, intent(in) :: x
            real :: external_erfc
        end function
    end interface erfc
end module
program import_generic
    use generic_names, only: erfc
    implicit none
    print '(i4)', 59
end program
"""
    f.write_text(text)
    candidate = run(a.candidate.resolve(), f)
    assert not candidate.returncode and candidate.stdout.split() == [b"59"], candidate
    f.write_text(text.replace("print '(i4)', 59", "print *, erfc(0)"))
    candidate = run(a.candidate.resolve(), "--check", f)
    assert candidate.returncode and b"external generic INTERFACE" in candidate.stderr, candidate
print("PASS explicit external CHARACTER lengths and non-callable dummy attributes")
