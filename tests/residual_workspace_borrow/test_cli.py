"""Verify frame-limited module borrows to an automatic REAL TARGET."""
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
        return subprocess.run(argv,cwd=cwd,capture_output=True,text=True,timeout=30)

    p.write_text(source,encoding="ascii")
    built=run(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
    assert built.returncode==0,built
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert len(f.stdout.splitlines())==2,f

    for before,after,diagnostic in (
        ("residual_vector=>work","residual_vector=>work(:)","pointer"),
        ("real, target :: work(n)","real :: work(n)","pointer"),
        ("    residual_vector=>work\n","","borrower"),
        ("f=objective(x)","f=objective(work)","distinct"),
        ("    residual_vector=>work\n","    residual_vector=>work\n    residual_vector=>work\n","active borrower"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,p)
        assert f.returncode!=0 and not f.stdout and diagnostic in f.stderr.lower(),f

    # The second activation must not inherit the first activation's lease.
    stale=source.replace("    residual_vector=>work","    if(val>0.1)residual_vector=>work",1)
    p.write_text(stale,encoding="ascii")
    f=run(args.candidate,p)
    assert f.returncode!=0 and len(f.stdout.splitlines())==1 and "borrower" in f.stderr.lower(),f
