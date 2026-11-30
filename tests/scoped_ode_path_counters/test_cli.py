"""Checked scoped ODE calls can reset and advance direct module path counters."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
base = Path(__file__).resolve().parents[1]
pristine = (base / "scoped_ode_callbacks" / "witness.f90").read_text(encoding="ascii")
decl = """module path_counters
    implicit none
    integer :: accepted, rejected, saved_points
end module
"""
source = (
    decl + pristine
    .replace("\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n",
             "\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n"
             "    use path_counters, only: accepted, rejected, saved_points\n", 1)
    .replace("    t=t0\n",
             "    accepted=0\n    rejected=0\n    saved_points=0\n    t=t0\n", 1)
    .replace("    call step(y,dy,t,h,eps,scale,used,next,slope)\n",
             "    call step(y,dy,t,h,eps,scale,used,next,slope)\n"
             "    accepted=accepted+1\n"
             "    saved_points=saved_points+1\n    saved_points=saved_points+1\n", 1)
    .replace("    use analytic_scope_api, only: run_scoped\n",
             "    use analytic_scope_api, only: run_scoped\n    use path_counters\n", 1)
    .replace("    total=run_scoped(x)\n    print '(f8.2)',total\n",
             "    accepted=-71\n    rejected=-81\n    saved_points=-91\n"
             "    total=run_scoped(x)\n"
             "    print '(f8.2,3(1x,i0))',total,accepted,rejected,saved_points\n"
             "    accepted=71\n    rejected=81\n    saved_points=91\n"
             "    total=run_scoped(x)\n"
             "    print '(f8.2,3(1x,i0))',total,accepted,rejected,saved_points\n", 1)
)
with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "counters.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    p.write_text(source, encoding="ascii")
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", p, "-o", "gnu")
    assert result.returncode == 0, result
    g = run("./gnu")
    f = run(args.candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert g.stdout == "   18.00 1 0 2\n   18.00 1 0 2\n", g

    for op, counters in (("==", "1 0 2"), ("/=", "0 1 2")):
        conditional = source.replace("    accepted=accepted+1\n",
            f"    if (used {op} h) then\n"
             "        accepted=accepted+1\n"
             "    else\n"
             "        rejected=rejected+1\n"
             "    end if\n", 1)
        p.write_text(conditional, encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu")
        assert built.returncode == 0, built
        g, f = run("./gnu"), run(args.candidate, p)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout == (f"   18.00 {counters}\n" * 2), f

    for prior, changed in (
        ("    accepted=accepted+1", "    accepted=rejected+1"),
        ("    accepted=accepted+1", "    accepted=accepted+2"),
        ("    accepted=0", "    accepted=accepted+1"),
        ("    accepted=0", "    if (h0 > 0.0) then\n    accepted=0\n    end if"),
        ("    call slope(t,y,dy)", "    if (h0 > 0.0) call slope(t,y,dy)"),
        ("    accepted=accepted+1", "    print *, accepted\n    accepted=accepted+1"),
        ("subroutine constant_slope(t,x,y)\n", "subroutine constant_slope(t,x,y)\n"
         "    use path_counters, only: accepted\n"),
        ("    real function run_scoped(x)", "    pure real function run_scoped(x)"),
    ):
        assert prior in source
        text = source.replace(prior, changed, 1)
        if "subroutine constant_slope" in prior:
            text = text.replace("    y=2.0", "    y=2.0\n    accepted=0", 1)
        p.write_text(text, encoding="ascii")
        f = run(args.candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and f.stderr, (changed, f)

    # A state-writing procedure is not admitted when evaluating an output item.
    p.write_text(source.replace("    total=run_scoped(x)\n",
                                "    print '(f8.2)', run_scoped(x)\n", 1), encoding="ascii")
    f = run(args.candidate, p)
    assert f.returncode != 0 and not f.stdout and f.stderr, f
