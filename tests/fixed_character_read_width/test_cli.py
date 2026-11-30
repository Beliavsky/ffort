"""A narrower field pads the destination and a wider field skips leading columns."""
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
    src, data, exe = (wd / s for s in ("case.f90", "test.dat", "reference.exe"))
    src.write_text(source)
    data.write_text("abcdefg\nabcdefg\nabcd\n")
    def run(*args):
        return subprocess.run(args, cwd=wd, input="wxyz\n", capture_output=True, text=True, timeout=30)
    b=run(gnu,"-std=f2018","-fcheck=all",src,"-o",exe)
    assert b.returncode==0,b
    f,g=run(ff,"--resource",f"test.dat={data}",src),run(exe)
    assert f.returncode==g.returncode==0 and f.stdout==g.stdout=="<ab >\n<cde>\n<bcd>\n<xyz>\n",(f,g)
    for fmt in ("(a0)","(a65537)","(a-2)","(a2,a2)"):
        src.write_text(source.replace("(a2)",fmt))
        assert run(ff,"--check",src).returncode==1
print("PASS A width, scalar and element transfer, short record padding, standard input and format guards")
