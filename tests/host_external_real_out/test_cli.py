"""Check scalar REAL OUT from a contained procedure through the host USE."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
a=p.parse_args()
source=Path(__file__).with_name("host.f90").read_text(encoding="ascii")
with tempfile.TemporaryDirectory() as d:
    path=Path(d,"host.f90")
    def run(*args):
        return subprocess.run(args,cwd=d,capture_output=True,text=True,timeout=60)
    path.write_text(source,encoding="ascii")
    b=run(a.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert b.returncode==0,b
    g,f=run("./gnu"),run(a.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["7.0"]
    child_module = """module arithmetic
    implicit none
    interface bump
        module procedure bump_i
    end interface
    contains
        subroutine bump_i(n)
            integer, intent(inout) :: n
            n=n+2
        end subroutine
end module
"""
    ordinary = (child_module+source.replace("use api, only: fill","use api, only: fill\n    use arithmetic, only: bump")
               .replace("        real :: local","        real :: local\n        integer :: a(2)\n        a=[1,10]\n        call bump(a(1))\n        if(a(1)/=3.or.a(2)/=10)error stop 1"))
    path.write_text(ordinary,encoding="ascii")
    b=run(a.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert b.returncode==0,b
    g,f=run("./gnu"),run(a.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    for content,expected in [
        (source.replace("real :: local","real :: local, fill"),"data object"),
        (source.replace("call fill(sample)","call fill(result)"),"external call"),
        (source.replace("a=3.5","if(.false.)a=3.5"),"uninitialized"),
    ]:
        path.write_text(content,encoding="ascii")
        f=run(a.candidate,path)
        assert f.returncode!=0 and expected in f.stderr.lower(),f
