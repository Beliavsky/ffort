"""Exact explicit interface for a writable matrix and integer output vector."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as d:
    wd = Path(d)
    src, exe = wd / "case.f90", wd / "gnu.exe"
    def run(*args):
        return subprocess.run(args,cwd=wd,capture_output=True,text=True,timeout=30)
    src.write_text(source)
    built=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
    assert built.returncode==0,built
    f,g=run(ff,src),run(exe)
    assert f.returncode==g.returncode==0 and f.stdout==g.stdout,(f,g)
    assert f.stdout.split()==["3","4","6.0","6.0","7.0","7.0"],f
    windows = source.replace("a(2,2)", "a(3,4)").replace("p(2)\n", "p(4)\n")
    windows = windows.replace("    a=5.0\n", "    a=5.0\n    p=-99\n")
    windows = windows.replace("call update(a,p)", "call update(a(2:3,2:3),p(2:3))")
    windows = windows.replace("(2i3,4f5.1)", "(4i4,12f5.1)")
    src.write_text(windows)
    built=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
    assert built.returncode==0,built
    f,g=run(ff,src),run(exe)
    assert f.returncode==g.returncode==0 and f.stdout==g.stdout,(f,g)
    assert f.stdout.split()==["-99","3","4","-99",
                              "5.0","5.0","5.0","5.0","6.0","6.0",
                              "5.0","7.0","7.0","5.0","5.0","5.0"],f
    with_flag = source.replace("update(a,p)", "update(a,p,done)")
    with_flag = with_flag.replace(
        "            integer, dimension(:), intent(out) :: p",
        "            integer, dimension(:), intent(out) :: p\n"
        "            logical, intent(out) :: done")
    with_flag = with_flag.replace("    integer :: j\n", "    logical, intent(out) :: done\n    integer :: j\n")
    with_flag = with_flag.replace("    do j=1,size(p)", "    done=size(a,1)==size(a,2)\n    do j=1,size(p)")
    with_flag = with_flag.replace("    integer :: p(2)", "    integer :: p(2)\n    logical :: done")
    with_flag = with_flag.replace("    print '(2i3,4f5.1)',p,a", "    print '(2i3,4f5.1,1x,l1)',p,a,done")
    src.write_text(with_flag)
    built=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
    assert built.returncode==0,built
    f,g=run(ff,src),run(exe)
    assert f.returncode==g.returncode==0 and f.stdout==g.stdout and f.stdout.strip().endswith("T"),(f,g)
    for bad in (
        source.replace("    use arrays_api, only: update\n",""),
        source.replace("call update(a,p)","call update(a(:,1),p)"),
        source.replace("            integer, dimension(:), intent(out) :: p","            real, dimension(:), intent(out) :: p"),
    ):
        src.write_text(bad)
        denied=run(ff,"--check",src)
        assert denied.returncode==1,denied
print("PASS explicit rank-two REAL INOUT and rank-one INTEGER OUT interface; rank/type/shape guards")
