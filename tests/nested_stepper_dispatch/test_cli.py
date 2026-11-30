"""Verify three distinct scoped procedure handles in nested ODE dispatch."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source=Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    p=Path(cwd,"witness.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=45)

    p.write_text(source,encoding="ascii")
    built=run(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
    assert built.returncode==0,built
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["0.250","1.500","-3.000","0.500","2.000","-4.000"],f

    for before,after in (
        ("scale,hdid,hnext,derivs)", "scale,hdid,hdid,derivs)"),
        ("scale,hdid,hnext,derivs)", "scale,hdid,hnext,run_step)"),
        ("real(rp), intent(out) :: hnext", "real(rp), intent(in) :: hnext"),
        ("relay_step(y,x,slopes,fixed_step)", "relay_step(y,x,slopes,slopes)"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
