"""Check FLOAT's default INTEGER conversion and builtin name binding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
a=p.parse_args()
src="""program p
implicit none
integer :: j=7
real :: y(2)
y=float([j,-2])
print '(3f8.1)',float(j),y
end program
"""
with tempfile.TemporaryDirectory() as d:
    path=Path(d,"float.f90")
    def run(*argv):
        return subprocess.run(argv,cwd=d,capture_output=True,text=True,timeout=60)
    path.write_text(src,encoding="ascii")
    z=run(a.gnu,"-std=legacy","-fcheck=all",path,"-o","gnu")
    assert z.returncode==0,z
    g,f=run("./gnu"),run(a.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["7.0","7.0","-2.0"]
    for expr in ("float(1.5)", "float(1_8)", "float(j,4)"):
        path.write_text(src.replace("float(j),y",expr+",y"),encoding="ascii")
        f=run(a.candidate,"--check",path)
        assert f.returncode!=0 and "float" in f.stderr.lower(),f
    path.write_text("""module conversions
    implicit none
contains
    real function float(i)
        integer, intent(in) :: i
        float=real(i+10)
    end function
end module
program check_binding
    use conversions, only: float
    implicit none
    print '(f8.1)',float(2)
end program
""", encoding="ascii")
    z=run(a.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert z.returncode==0,z
    g,f=run("./gnu"),run(a.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["12.0"]
