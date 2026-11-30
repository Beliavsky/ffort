"""The MAIN vector is copied back in place without rebinding its views."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source=Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    src=Path(cwd,"witness.f90")
    def run(*argv):
        return subprocess.run(argv,cwd=cwd,capture_output=True,text=True,timeout=30)

    for option in ("", "(8)"):
        text=source.replace("real, ",f"real{option}, ")
        src.write_text(text,encoding="ascii")
        g=run(args.gnu,"-std=f2018","-fcheck=all",src,"-o","ref")
        assert g.returncode==0,g
        g=run("./ref")
        f=run(args.candidate,src)
        assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
        assert f.stdout=="    2.00    4.00    6.00\n",f

    for actual in ("x(:)", "right", "(x)", "x+x"):
        src.write_text(source.replace("call update(x,failed)",f"call update({actual},failed)"),encoding="ascii")
        f=run(args.candidate,"--check",src)
        assert f.returncode!=0 and not f.stdout and f.stderr,f

    variant=source.replace("logical, intent(out) :: failed","logical, intent(inout) :: failed")
    src.write_text(variant,encoding="ascii")
    f=run(args.candidate,"--check",src)
    assert f.returncode!=0 and not f.stdout and f.stderr,f
