"""Check joint dirty-array and scalar result propagation."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("selection.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "select.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(float, ref.stdout.split())) == list(map(float, act.stdout.split()))
    for old, new in (
        ("pick(n,a,place,result)", "pick(n,(a),place,result)"),
        ("pick(n,a,place,result)", "pick(n,a,place,(result))"),
        ("middle(6,a,r)", "middle(6,a,a(1))"),
        ("middle(6,a,r)", "middle(8,a,r)"),
        ("    do i=1,k", "    k=n\n    do i=1,k"),
    ):
        source.write_text(fixture.replace(old,new,1))
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, (old, new, act)
    source.write_text(fixture.replace("call middle(6,a,r)","call middle(0,a,r)",1))
    act = run(args.candidate, str(source))
    assert act.returncode == 1 and "Invalid rank:" in act.stdout, act
