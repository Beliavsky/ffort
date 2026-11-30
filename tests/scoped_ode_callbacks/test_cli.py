"""Scope and activation of a local derivative and imported stepper pair."""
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

    def equal(case):
        p.write_text(case, encoding="ascii")
        g = run(args.gnu, "-std=f2018", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", p, "-o", "gnu")
        assert g.returncode == 0, g
        g=run("./gnu")
        f=run(args.candidate,p)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g,f)
        assert g.stdout == "   18.00\n", g

    equal(source)
    readonly=(
        """module slope_data
    implicit none
    integer :: offset
    real :: rate
end module
"""+source.replace("subroutine constant_slope(t,x,y)\n",
                     "subroutine constant_slope(t,x,y)\n    use slope_data\n",1)
                  .replace("    y=2.0","    y=offset+rate",1)
                  .replace("    use analytic_scope_api, only: run_scoped\n",
                           "    use analytic_scope_api, only: run_scoped\n    use slope_data\n",1)
                  .replace("    x=[1.0,2.0,3.0]","    x=[1.0,2.0,3.0]\n    offset=1\n    rate=1.0",1)
    )
    equal(readonly)

    for before,after in (
        ("constant_slope,step)", "constant_slope,constant_slope)"),
        ("    endpoint=work", "    endpoint=work\n    print *, 0"),
        ("    scale=1.0", "    scale=1.0\n    print *, 0"),
        ("    call slope(t,y,update)", "    print *, 0\n    call slope(t,y,update)"),
        ("    real, intent(inout) :: y(:)\n    real, intent(in) :: dy(:)\n    real, intent(inout) :: t\n    real, intent(in) :: h,eps\n    real, intent(in) :: scale(:)\n    real, intent(out) :: used,next\n    real :: update", 
         "    real, intent(inout) :: y(:)\n    real, intent(in) :: dy(:)\n    real, intent(inout) :: t\n    real, intent(in) :: h,eps\n    real, intent(in) :: scale(:)\n    real, intent(out) :: used,next\n    real(8) :: update"),
    ):
        assert before in source
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout and f.stderr,f

    # The derivative can read its module leaf but may not modify it.
    p.write_text(readonly.replace("    y=offset+rate","    y=offset+rate\n    rate=0.0"),encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout and f.stderr,f
