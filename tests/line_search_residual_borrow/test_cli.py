"""Keep the scoped residual update even if a trial step is rejected."""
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

    accepted,rejected=[line.split() for line in f.stdout.splitlines()]
    assert [float(v) for v in accepted[1:]]==[0.5,0.0,0.25,-0.5,0.5],f
    assert float(rejected[1])==0.0 and float(rejected[-1])==2.0**(-24),f

    for before,after in (
        ("    residual_vector=>work", "    if(step>0.1)residual_vector=>work"),
        ("    x=xold+p\n    f=func(x)", "    f=func(x)\n    x=xold+p"),
        ("f=func(x)","f=func(x(:))"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,p)
        assert f.returncode!=0 and f.stderr,f
        if before.startswith("    residual_vector"):
            assert len(f.stdout.splitlines())==1 and "borrower" in f.stderr.lower(),f
        else:
            assert not f.stdout,f

    # A TARGET borrowed by the objective cannot also be a writable relay
    # actual, even if the relay would stage it in a different descriptor.
    p.write_text(source.replace(",g,p,x,f,1.0,check,objective",
        ",g,p,work,f,1.0,check,objective",1),encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout,f

    # A second, unrelated store in the callback is outside the proved effect.
    p.write_text(source.replace("        objective=0.5*",
        "        residual_vector(1)=0.0\n        objective=0.5*",1),encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout,f
