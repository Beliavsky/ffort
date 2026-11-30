"""Explicit module REAL pointer NULL initialization is one-time and not inferred."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe,gnu=args.candidate.resolve(),args.gnu.resolve()
base=Path(__file__).resolve().parents[1]
original=(base/"module_real_pointer_owner"/"owner.f90").read_text(encoding="ascii")
source=original.replace("coordinates(:)","coordinates(:) => null()",1)
source=source.replace("real, pointer :: values(:,:)","real(kind=8), dimension(:,:), pointer :: values => null()",1)
source=source.replace("        nullify(coordinates, values)\n","",1)
source=source.replace("contains\n","contains\n    subroutine show()\n        print '(2l2)',associated(coordinates),associated(values)\n    end subroutine\n",1)
source=source.replace("only: prepare, clear, coordinates, values","only: prepare, clear, coordinates, values, show",1)
source=source.replace("    call prepare(2,3)","    call show()\n    call prepare(2,3)",1)
source=source.replace("    call clear()","    call show()\n    call clear()",1)
source=source.replace("    call prepare(3,2)","    call show()\n    call prepare(3,2)",1)

with tempfile.TemporaryDirectory() as temp:
    path=Path(temp,"owner.f90")
    ref=Path(temp,"reference")
    def run(*argv):
        return subprocess.run(argv,cwd=temp,capture_output=True,text=True,timeout=30)
    path.write_text(source,encoding="ascii")
    b=run(gnu,"-std=f2018","-fcheck=all",path,"-o",ref)
    assert b.returncode==0,b
    g,f=run(ref),run(exe,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["F","F","2.000","3.000","T","T","F","F","2.000","3.000"],f
    path.write_text(source.replace("coordinates(:) => null()","coordinates(:)",1),encoding="ascii")
    f=run(exe,path)
    assert f.returncode!=0 and "undefined" in f.stderr.lower() and not f.stdout,f
    for wrong in ("coordinates(:) => null(coordinates)", "coordinates(:) = 0.0", "coordinates(:) => values(:,1)"):
        path.write_text(source.replace("coordinates(:) => null()",wrong,1),encoding="ascii")
        f=run(exe,"--check",path)
        assert f.returncode!=0 and not f.stdout,f
