"""Pass a definite trial point to a read-only scalar callback."""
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
    assert [line.split()[0] for line in f.stdout.splitlines()]==["F","T"],f

    # The special OUT point is not readable until the trial has been set.
    p.write_text(source.replace("    x=xold+p\n    f=func(x)","    f=func(x)\n    x=xold+p"),encoding="ascii")
    f=run(args.candidate,p)
    assert f.returncode!=0 and not f.stdout and "uninitialized" in f.stderr.lower(),f

    p.write_text(source.replace("func(x)\n    check","func(x(:))\n    check"),encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout,f
