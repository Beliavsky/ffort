"""List-directed nested matrix READ follows Fortran traversal order."""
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

with tempfile.TemporaryDirectory() as dirname:
    wd = Path(dirname)
    src, data, exe = (wd / f for f in ("witness.f90", "test.dat", "gnu.exe"))

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    cases = [
        (source, "2 3\n11,,2*13\n23 / 999\n77\n", [0,3,4,11,13,-12,23,13,-23,0,77]),
        (source, "2 3\n11 12 13 21 22 23\n77\n", [0,3,4,11,21,12,22,13,23,0,77]),
        (source, "0 3\n11\n77\n", [0,1,-8,-11,-21,-12,-22,-13,-23,0,77]),
        (source, "2 0\n11\n77\n", [0,3,1,-11,-21,-12,-22,-13,-23,0,77]),
        (source.replace("j=1,m),i=1,n", "i=1,n),j=1,m"),
         "2 3\n11 12 13 21 22 23\n77\n", [0,3,4,11,12,13,21,22,23,0,77]),
    ]
    for text, contents, expected in cases:
        src.write_text(text)
        data.write_text(contents)
        built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
        assert built.returncode == 0, built
        f, g = run(ff, "--resource", f"test.dat={data}", src), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f,g)
        assert list(map(int, f.stdout.split())) == expected, f
    vector = """program witness
    implicit none
    integer, parameter :: n=3
    integer :: i,status,next,data(4)
    data=-11
    open(17,file='test.dat',status='old')
    read(17,*,iostat=status) (data(i),i=1,n)
    print '(6i5)',status,i,data
    read(17,*) next
    print '(i5)',next
end program
"""
    src.write_text(vector)
    data.write_text("2*,5 / 999\n77\n")
    built=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
    assert built.returncode==0,built
    f,g=run(ff,"--resource",f"test.dat={data}",src),run(exe)
    assert f.returncode==g.returncode==0 and f.stdout==g.stdout,(f,g)
    assert list(map(int,f.stdout.split()))==[0,4,-11,-11,5,-11,77], f
    for from_, to in (("a(i,j)", "a(j,j)"), ("a(i,j)", "a(i+0,j)"), ("i=1,n)", "i=1,n,2)"),
                      ("i=1,n)", "i=1,i)"), ("j=1,m)", "j=1,s)")):
        src.write_text(source.replace(from_, to))
        assert run(ff, "--check", src).returncode == 1, (from_,to)
    src.write_text(source)
    data.write_text("3 3\n11 12 13\n")
    refused = run(ff,"--resource",f"test.dat={data}",src)
    assert refused.returncode == 2 and "out of bounds" in refused.stderr,refused
print("PASS nested READ, both axis orders, repetition, null/slash, record discard, empty extents and bounded storage")
