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
    assert [float(x) for x in f.stdout.split()] == [
        2,3,4,1,99,1,2,3,4,99,3,4,1,2,99,3,4,1,2,99
    ], f
    for old,new in [
        ("rotate_prefix(4,1,a)", "rotate_prefix(4,1,(a))"),
        ("nonnegative_residue=modulo(x,m)", "x=x+1\n    nonnegative_residue=modulo(x,m)"),
        ("scratch(i)=a(j)", "scratch(i)=a(j+n)"),
    ]:
        path.write_text(source.replace(old,new))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0, (new,f)
    path.write_text(source.replace(
        "circular_index=lower+nonnegative_residue(i-lower,upper-lower+1)",
        "circular_index=upper+1"
    ))
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode != 0 and f.returncode != 0 and "bound" in f.stderr.lower() and not f.stdout,(g,f)
