"""An exact standalone interface receives detached strided matrix rows."""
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
    src,ref=wd/"rows.f90",wd/"gnu"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=30)

    src.write_text(source)
    compiled=run(gnu,"-std=f2018","-fcheck=all",src,"-o",ref)
    assert compiled.returncode==0,compiled
    g,f=run(ref),run(ff,src)
    assert g.returncode==f.returncode==0 and f.stdout==g.stdout,(g,f)
    assert f.stdout.splitlines()[0].split()==["5.0","10.0","14.0","6.0","11.0","15.0","7.0","12.0","16.0","8.0","13.0","17.0"]
    for wrong in (source.replace("mapped(i,:)","mapped(i+0,:)"),
                  source.replace("mapped(i,:)","grid(i,:)"),
                  source.replace("mapped(i,:)","mapped(i,1:4:2)")):
        src.write_text(wrong)
        f=run(ff,"--check",src)
        assert f.returncode!=0 and not f.stdout,f
    src.write_text(source.replace("mapped(3,4)","mapped(3,3)"))
    f=run(ff,src)
    assert f.returncode==2 and "row extent differs" in f.stderr and not f.stdout,f
