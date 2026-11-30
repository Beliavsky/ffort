"""Frozen disjoint writable section offsets, including two sections of one owner."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True,type=lambda s:Path(s).resolve())
p.add_argument("--gnu",required=True,type=lambda s:Path(s).resolve())
args=p.parse_args()
src=Path(__file__).with_name("swap.f90").resolve()

with tempfile.TemporaryDirectory() as t:
    wd=Path(t)
    ref=wd/"ref"
    def run(*argv):
        return subprocess.run(argv,cwd=wd,text=True,capture_output=True,timeout=35)

    g=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",src,"-o",ref)
    assert g.returncode==0,g
    native,f=run(ref),run(args.candidate,src)
    assert native.returncode==f.returncode==0,(native,f)
    assert native.stdout.split()==f.stdout.split()==str("399 600 601 402 499 500 501 502 599 400 401 602").split(),(native,f)
    print("PASS: only the selected cells of two disjoint same-owner columns change")
    bad=wd/"bad.f90"
    for old,new,look in [
        ("a(0:1,6)","a(1:2,4)","overlap"),
        ("a(0:1,6)","a(0:0,6)","fewer elements"),
    ]:
        bad.write_text(src.read_text().replace(old,new,1))
        f=run(args.candidate,bad)
        assert f.returncode!=0 and not f.stdout and look in f.stderr.lower(),f
    print("PASS: overlapping and short writable sections rejected before output")

    # Same swap from a bundled external caller, with one reversed section.
    scoped=wd/"nested.f90"
    source=src.read_text().replace("program p", "subroutine worker()",1)
    source=source.replace("end program","end subroutine worker",1)
    source=source.replace("exchange(2,a(0:1,4)","exchange(2,a(1:0:-1,4)",1)
    scoped.write_text("program p\n  implicit none\n  call worker()\nend program\n"+source)
    g=run(args.gnu,"-std=f2008","-pedantic-errors","-fcheck=all",scoped,"-o",ref)
    assert g.returncode==0,g
    native,f=run(ref),run(args.candidate,scoped)
    assert native.returncode==f.returncode==0,(native,f)
    assert native.stdout.split()==f.stdout.split()=="399 601 600 402 499 500 501 502 599 401 400 602".split(),(native,f)
    print("PASS: nested external caller preserves reverse section order on copyback")
