"""A scoped explicit-interface REAL search returns an INTEGER without writes."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate",type=Path,required=True)
p.add_argument("--gnu",type=Path,required=True)
a=p.parse_args()
ff,gnu=a.candidate.resolve(),a.gnu.resolve()
source=Path(__file__).with_name("witness.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd=Path(tmp)
    src,ref=wd/"search.f90",wd/"gnu"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=30)
    src.write_text(source)
    built=run(gnu,"-std=f2018","-fcheck=all",src,"-o",ref)
    assert built.returncode==0,built
    g,f=run(ref),run(ff,src)
    assert g.returncode==f.returncode==0 and f.stdout==g.stdout=="    4.25\n",(g,f)
    for wrong in (source.replace("    i=1","    print *, 953\n    i=1"),
                  source.replace("    integer :: i,n","    integer, save :: i,n"),
                  source.replace("    i=1","    items(1)=5.0\n    i=1")):
        src.write_text(wrong)
        f=run(ff,"--check",src)
        assert f.returncode!=0 and not f.stdout,f
