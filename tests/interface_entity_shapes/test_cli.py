"""Explicit interfaces must preserve the shape of each declared entity."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
fixture = Path(__file__).resolve().parents[1] / "callback_integer_saved_input" / "relay.f90"
original = fixture.read_text(encoding="ascii")


def grouped(array_first):
    def combine(match):
        indent, scalar, vector = match.groups()
        entities = [scalar, vector]
        if array_first:
            entities.reverse()
        return indent + "real(rp), intent(in) :: " + ", ".join(entities)

    # Deliberately leave the definitions unchanged. Exercise the mixed
    # declarations in module, nested callback, inline and MAIN interfaces.
    source, count = re.subn(
        r"(^ +)real\(rp\), intent\(in\) :: (x|t)\n +real\(rp\), intent\(in\) :: (y\(:\)|u\(:\))",
        combine, original, flags=re.M,
    )
    assert count == 10, count
    return source


with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "entity_shapes.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    for array_first in (False, True):
        path.write_text(grouped(array_first), encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert built.returncode == 0, built
        g = run("./gnu")
        f = run(args.candidate, path)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout.split() == ["12.00", "24.00"], f

    # An actual shape conflict must still fail. The MAIN-visible prototype
    # must not accept a vector when its corresponding dummy is a scalar.
    bad = grouped(False)
    begin = bad.index("        subroutine stage_value(")
    end = bad.index("        end subroutine", begin)
    bad = bad[:begin] + bad[begin:end].replace(":: x, y(:)", ":: x, y", 1) + bad[end:]
    path.write_text(bad, encoding="ascii")
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    f = run(args.candidate, "--check", path)
    assert g.returncode != 0 and "rank" in g.stderr.lower(), g
    assert f.returncode != 0 and "inconsistent module interface for stage_value" in f.stderr.lower(), f
