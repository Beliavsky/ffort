"""Owning record element assignment through a private assumed-shape INOUT dummy."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True,type=lambda p:Path(p).resolve())
parser.add_argument("--gnu",required=True,type=lambda p:Path(p).resolve())
args=parser.parse_args()
source=Path(__file__).with_name("copy.f90").resolve()

with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    native=wd/"native"

    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=40)

    build=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",source,"-o",native)
    assert build.returncode==0,build
    gn,ff=run(native),run(args.candidate,source)
    assert gn.returncode==ff.returncode==0,(gn,ff)
    assert gn.stdout.split()==ff.stdout.split()==["-4","8","7","3","8","7","6","12"],(gn,ff)
    print("PASS: copied mixed child payloads resize, self-assignment is safe, caller bounds and neighbors survive")

    for ix in ("0","4"):
        bad=wd/"bad.f90"
        bad.write_text(source.read_text().replace("copy_neighbor(arr,1,2)",f"copy_neighbor(arr,1,{ix})"))
        ff=run(args.candidate,bad)
        assert ff.returncode!=0 and not ff.stdout and "bound" in ff.stderr.lower(),ff
    print("PASS: destination selectors checked against rebased dummy bounds")
