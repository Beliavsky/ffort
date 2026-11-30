"""A module scalar function can consume a locally declared array result."""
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
    assert f.stdout.split()==["98.00"],f

    # A local explicit interface sets the caller's names. The bundled
    # implementation may name its positional dummy differently.
    interface, implementation = source.rsplit("function residual(x)", 1)
    renamed = interface + "function residual(point)" + implementation.replace("x", "point")
    p.write_text(renamed, encoding="ascii")
    assert run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu").returncode == 0
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    p.write_text(renamed.replace("residual(x)**2", "residual(x=x)**2"), encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout and f.stderr, f

    for before,after in (
        ("residual(x)**2","residual(x(:))**2"),
        ("    residual(1)=","    print *, 99\n    residual(1)="),
        ("real :: residual(size(x))","real :: residual(size(x)+1)"),
    ):
        p.write_text(source.replace(before,after,1),encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
