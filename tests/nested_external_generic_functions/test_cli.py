"""An external function resolves nested generic calls from its own USE only."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    source, exe = wd / "example.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=40)

    source.write_text(case)
    checked = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", exe)
    assert checked.returncode == 0, checked
    a, b = run(ff, source), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["28"], a
    for bad in (
        case.replace("    use interfaces, only: choose\n", "")
            .replace("    use interfaces, only: nested", "    use interfaces, only: choose,nested"),
        case.replace("choose(x=a)", "choose(y=a)"),
        case.replace("function nested(n)\n    use", "pure function nested(n)\n    use"),
        case.replace("nested=sum(choose(x=a))+choose(3)", "nested=nested(n)"),
    ):
        source.write_text(bad)
        r = run(ff, "--check", source)
        assert r.returncode == 1 and "Backtrace" not in r.stderr, r
print("PASS nested external generic scalar/vector returns, exact USE and declaration ownership")
