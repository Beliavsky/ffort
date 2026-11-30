"""Verify bounded positional fields and format slash on matrix/vector input."""
import argparse
from pathlib import Path
import subprocess
import tempfile

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("--candidate", required=True, type=Path)
cli.add_argument("--gnu", required=True, type=Path)
args = cli.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    src, data, exe = (wd / f for f in ("example.f90", "test.dat", "reference.exe"))

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    def reference(text, contents):
        src.write_text(text)
        data.write_text(contents)
        built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
        assert built.returncode == 0, built
        a, b = run(ff, "--resource", f"test.dat={data}", src), run(exe)
        assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
        return a.stdout

    records = "--xxaayybbzzcc\ndiscarded\nrow   1  2233\nbar  -7    4\n77\n"
    assert reference(source, records).split() == ["aa","bb","cc","row","bar","1","-7","22","0","33","4","77"]
    eof = """program missing_record
    implicit none
    character(3) :: labels(2)
    integer :: i,status
    open(16,file='test.dat',status='old')
    read(16,'(1x,2a1/)',iostat=status) (labels(i),i=1,2)
    if (status>=0) error stop
    print '(i3)', -1
end program
"""
    assert reference(eof, "xab\n").split() == ["-1"]
    for bad in (
        source.replace("2x,3a4/", "2x,3a4"),
        source.replace("2x,3a4/", "2x,3a4//"),
        source.replace("a3,3i4", "a3,3z4"),
        source.replace("labels(i),(mat(i,j)", "labels(j),(mat(i,j)"),
        source.replace("labels(i),(mat(i,j)", "labels(i),(mat(j,j)"),
    ):
        src.write_text(bad)
        rejected = run(ff, "--check", src)
        assert rejected.returncode == 1 and "Backtrace" not in rejected.stderr, rejected
    src.write_text(source.replace("2x,3a4/", "2x,4a4/"))
    data.write_text(records)
    rejected = run(ff, "--resource", f"test.dat={data}", src)
    assert rejected.returncode == 2 and "target count" in rejected.stderr, rejected
print("PASS repeated A/I fields, both A-width cases, slash advance/EOF, malformed formats and count checks")
