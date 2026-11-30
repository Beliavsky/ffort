"""Check INTEGER mask/result shape and writable indicator forwarding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("order.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "order.f90"
    ref = Path(tmp) / "reference"
    source.write_text(fixture)
    comp = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(ref))
    assert comp.returncode == 0, comp
    g, f = run(str(ref)), run(args.candidate, str(source))
    assert g.returncode == f.returncode == 0, (g, f)
    expected, actual = (list(map(float,x.stdout.split())) for x in (g,f))
    assert actual == expected and actual[-5:] == [1,3,4,2,-77], (g, f)
    for old, new in (
        ("call number(m,order)", "call number(m,(order))"),
        ("call number(m,order)", "call number(n,order)"),
        ("call number(m,order)", "call number(m,keep)"),
        ("order(j)=k", "keep(j)=k"),
        ("order(j)=k", "vals(j)=7d0"),
        ("masked_sort(6,x,4,keep,order)", "masked_sort(6,x,4,keep,keep)"),
    ):
        source.write_text(fixture.replace(old,new,1))
        f = run(args.candidate, "--check", str(source))
        assert f.returncode != 0, (old, new, f)
    source.write_text(fixture.replace("keep=[2,6,1,4,-88]", "keep=[2,7,1,4,-88]"))
    f = run(args.candidate, str(source))
    assert f.returncode != 0 and "bound" in f.stderr.lower() and not f.stdout, f
