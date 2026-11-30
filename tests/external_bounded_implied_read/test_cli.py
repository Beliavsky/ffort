"""List-directed vector input with independent scalar bounds and a nonunit start."""
import argparse
from pathlib import Path
import tempfile
import subprocess

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a=p.parse_args()
ff,gnu=a.candidate.resolve(),a.gnu.resolve()

source="""program test_bounds
    implicit none
    integer :: n,i
    real :: first(5),second(5)
    open(16,file='fixture.txt',status='old')
    read(16,*) n
    first=-1.0
    second=-2.0
    read(16,*) (first(i),i=1,n-1)
    print '(i3,5f6.1)', i,first
    read(16,*) (second(i),i=2,n)
    print '(i3,5f6.1)', i,second
    close(16)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    wd=Path(tmp)
    src, data, exe=(wd / n for n in ("example.f90","fixture.txt","ref"))
    def run(*argv):
        return subprocess.run(argv,cwd=wd,capture_output=True,text=True,timeout=30)
    for records in ("4\n0.25 1.5 3.75\n-7 0.125 8\n", "1\n\n\n"):
        src.write_text(source)
        data.write_text(records)
        g=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
        assert g.returncode==0,g
        g=run(exe)
        f=run(ff,"--resource",f"fixture.txt={data}",src)
        assert f.returncode==g.returncode==0 and f.stdout==g.stdout,(f,g)
    src.write_text(source.replace("i=1,n-1","i=1,i+2"))
    f=run(ff,"--check",src)
    assert f.returncode!=0 and not f.stdout,f
    src.write_text(source)
    data.write_text("7\n1 2 3 4 5 6\n7 8 9 10 11 12\n")
    f=run(ff,"--resource",f"fixture.txt={data}",src)
    assert f.returncode==2 and "out of bounds" in f.stderr and not f.stdout,f
