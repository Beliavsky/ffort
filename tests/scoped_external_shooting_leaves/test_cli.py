"""Bind several local explicit external SUBROUTINE interfaces by identity."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    p = Path(cwd, "witness.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=30)

    p.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu")
    assert built.returncode == 0, built
    g = run("./gnu")
    f = run(args.candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(v) for v in f.stdout.split()] == [4, 8, 11, 5, 11, 10], f

    # The explicit prototype names need not match the implementation for
    # positional calls; the read-only tail is staged separately from OUT.
    tail=(source.replace("    real :: left_time","    real :: left_time\n    integer :: skipped",1)
          .replace("only: left_time","only: left_time,skipped",1)
          .replace("only: probe,left_time","only: probe,left_time,skipped",1)
          .replace("    left_time=-1.0","    left_time=-1.0\n    skipped=1",1)
          .replace("work(size(v)), score(size(v))","work(size(v)-1), score(size(v)-1)",1)
          .replace("call load_left(left_time,v,work)","call load_left(left_time,v(skipped+1:),work)",1)
          .replace("y=x+[t,2*t,0.0]","y=x+t",1)
          .replace("residual(3)","residual(2)",1).replace("6f8.2","5f8.2",1))
    declaration, implementation=tail.rsplit("subroutine load_left(t,x,y)",1)
    tail=declaration+"subroutine load_left(start,x,y)"+implementation.replace(
        "real, intent(in) :: t\n", "real, intent(in) :: start\n",1).replace("y=x+t","y=x+start",1)
    p.write_text(tail, encoding="ascii")
    assert run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu").returncode == 0
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert [float(v) for v in f.stdout.split()]==[4,8,11,9,12], f
    for invalid_tail in ("v(skipped+1::2)", "v(skipped+1:3)", "x=v(skipped+1:)"):
        p.write_text(tail.replace("v(skipped+1:)",invalid_tail,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout and f.stderr,f

    for before, after in (
        ("call add_slope(2.0,work,score)", "call add_slope(2.0,work,work)"),
        ("call load_left(left_time,v,work)", "call load_left(left_time,v,v)"),
        ("    real, intent(in) :: x(:)\n    real, intent(out) :: y(:)\n    y=x+t",
         "    real(8), intent(in) :: x(:)\n    real, intent(out) :: y(:)\n    y=x+t"),
        ("subroutine load_left(t,x,y)\n    implicit none",
         "subroutine different_leaf(t,x,y)\n    implicit none"),
    ):
        assert before in source, before
        p.write_text(source.replace(before, after, 1), encoding="ascii")
        f = run(args.candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and f.stderr, f
