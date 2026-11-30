"""Check legacy CHARACTER entity lengths and nearby malformed suffixes."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
a = parser.parse_args()
source = Path(__file__).with_name("length.f90").read_text(encoding="ascii")
with tempfile.TemporaryDirectory() as d:
    path = Path(d,"length.f90")
    def run(*argv):
        return subprocess.run(argv,cwd=d,capture_output=True,text=True,timeout=60)
    path.write_text(source,encoding="ascii")
    built = run(a.gnu,"-std=legacy","-fcheck=all",path,"-o","gnu")
    assert built.returncode==0,built
    g,f=run("./gnu"),run(a.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["2","1","1","3","0","abxyQRS"]
    for invalid in ("65537","-1","1_8"):
        path.write_text(source.replace("text(2)*1","text(2)*"+invalid),encoding="ascii")
        f=run(a.candidate,"--check",path)
        assert f.returncode!=0 and "entity character length" in f.stderr.lower(),f
