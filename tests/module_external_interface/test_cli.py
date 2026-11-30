"""Exact public unnamed module subroutine interface to a bundled scalar external."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as dir_name:
    work = Path(dir_name)
    path = work / "closed.f90"

    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, text=True, timeout=20)

    for text in [
        source,
        source.replace("use interfaces, only: values", "use interfaces"),
        source.replace("use kinds\n", "").replace("real(sp)", "real(kind=4)"),
    ]:
        path.write_text(text)
        comp = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
        assert comp.returncode == 0, comp
        g = run("./reference")
        f = run(ff, path)
        assert g.returncode == f.returncode == 0 and f.stdout == g.stdout, (g, f)
        assert [float(i) for i in f.stdout.split()] == [3.0,4.0,5.0,6.0], f

    for old, new in [
        ("real(sp), intent(out) ::", "real(sp), intent(inout) ::"),
        ("real(sp), intent(in) ::", "real(8), intent(in) ::"),
        ("real(sp), intent(in) :: x", "real(sp), intent(in) :: x(:)"),
        ("real(sp), intent(in) ::", "real(sp), value, intent(in) ::"),
        ("real(sp), intent(out) :: a,b,c,d", "real(sp), intent(out) :: a,b,c"),
        ("call values(d=d,b=b,a=a,x=3.0,c=c)", "call values(d=d,b=b,a=b,x=3.0,c=c)"),
        ("subroutine values(x,a,b,c,d)\n    implicit", "subroutine wrong(x,a,b,c,d)\n    implicit"),
        ("module interfaces\n", "module interfaces\n    private\n"),
    ]:
        path.write_text(source.replace(old, new, 1))
        f = run(ff, "--check", path)
        assert f.returncode != 0, (old, new, f)
    mixed = Path(__file__).with_name("mixed.f90").read_text()
    for text in (mixed, mixed.replace("use formulas, only: offset, area", "use formulas")):
        path.write_text(text)
        comp = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
        assert comp.returncode == 0, comp
        g = run("./reference")
        f = run(ff, path)
        assert g.returncode == f.returncode == 0 and f.stdout == g.stdout, (g, f)
        assert f.stdout.split() == ["45", "2.25"], f

    for old, new in [
        ("integer(wide) :: area", "integer :: area"),
        ("integer(wide) :: area", "integer(wide) :: unrelated"),
        ("integer(wide) :: area", "integer(wide) :: area(1)"),
        ("integer(wide), intent(in) :: length,width", "integer(wide), intent(inout) :: length,width"),
        ("area(5_wide,9_wide)", "area(5_wide,9)"),
        ("use formulas, only: offset, area", "use formulas, only: offset"),
        ("    end interface", """        subroutine offset(x,y)
            real, intent(in) :: x
            real, intent(out) :: y
        end subroutine offset
    end interface"""),
    ]:
        path.write_text(mixed.replace(old, new, 1))
        f = run(ff, "--check", path)
        assert f.returncode != 0, (old, new, f)
print("PASS unnamed module scalar interface, kind USE source, keywords and association guards")
