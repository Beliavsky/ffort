"""Check local free logical unit selection and bounded vector output."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("unit.f90").read_text()


def run(*cmd, cwd):
    return subprocess.run(cmd,cwd=cwd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    directory=Path(tmp)
    src=directory/"test.f90"
    exe=directory/"reference"
    gnu=directory/"gnu"
    ffort=directory/"ffort"
    gnu.mkdir()
    ffort.mkdir()
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe),cwd=directory)
    assert g.returncode==0,g
    g=run(str(exe),cwd=gnu)
    unregistered=run(args.candidate,str(src),cwd=ffort)
    assert unregistered.returncode!=0 and "not an authorized resource" in unregistered.stderr
    f=run(args.candidate,"--output-resource","taken.txt","--output-resource","values.txt",
          "--output-resource","empty.txt","--show-output","values.txt",
          str(src),cwd=ffort)
    assert g.returncode==f.returncode==0,(g,f)
    assert g.stdout.split()==["1"] and f.stdout.split()[0]=="1",(g,f)
    assert f.stdout.splitlines(keepends=True)[1:]==(gnu/"values.txt").read_text().splitlines(keepends=True)
    assert (gnu/"empty.txt").read_bytes()==b""
    empty=run(args.candidate,"--output-resource","taken.txt","--output-resource","values.txt",
              "--output-resource","empty.txt","--show-output","empty.txt",str(src),cwd=ffort)
    assert empty.returncode==0 and empty.stdout.split()==["1"],empty
    assert not list(ffort.iterdir())
    for old,new in (
        ("find_opening(unit)","find_opening((unit))"),
        ("close(unit=unit)","close(unit=i)"),
        ("do i=1,n","do i=1,n+1"),
        ("inquire(unit=slot","inquire(unit=found"),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,"--check",str(src),cwd=ffort)
        assert f.returncode!=0,(old,new,f)
