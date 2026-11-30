import argparse
import subprocess
import tempfile
from pathlib import Path

parse = argparse.ArgumentParser()
parse.add_argument("--candidate", required=True)
parse.add_argument("--gnu", required=True)
args = parse.parse_args()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)

    path = Path(tmp, "test.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    records = [line.split() for line in f.stdout.splitlines()]
    assert [row[3] for row in records[:-1]] == list("FFFTTFFFT"), f
    assert all(row[2] == "77.0" for row in records[:-1]), f
    assert records[-1] == ["0.0","1.0","2.0","4.0"], f
    for old,new in [
        ("shift_box(2,lo,hi,x,done)", "shift_box(2,x,hi,x,done)"),
        ("sign_step(2,x,done)", "sign_step(2,(x),done)"),
        ("shift_box(2,lo,hi,x,done)", "shift_box(2,lo,hi,x,.true.)"),
    ]:
        path.write_text(source.replace(old,new))
        f = run(args.candidate,"--check",path)
        assert f.returncode != 0, (new,f)
