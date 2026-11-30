"""Check forwarding and mixed vector/matrix starting offsets."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
fixture=Path(__file__).with_name("mixed.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd,text=True,capture_output=True,timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp)/"mixed.f90"
    exe=Path(tmp)/"reference"
    src.write_text(fixture)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==[104,71,6,9,72]
    whole=fixture.replace("call add_window(2,-0.5d0,a(2,2),1,y(2),1)",
                          "call add_window(2,-0.5d0,a(2,2),1,y,1)")
    whole=whole.replace("71d0,6d0,9d0,72d0","69d0,5d0,12d0,72d0")
    src.write_text(whole)
    g=run(args.gnu,"-std=f2018","-fcheck=all",str(src),"-o",str(exe))
    assert g.returncode==0,g
    g,f=run(str(exe)),run(args.candidate,str(src))
    assert g.returncode==f.returncode==0,(g,f)
    a,b=(list(map(float,x.stdout.split())) for x in (g,f))
    assert a==b==[104,69,5,12,72],(a,b)
    for old,new,message in (
        ("dot_window(2,a(2,2),1,y(2),1)", "dot_window(4,a(2,2),1,y(2),1)", "exceeds"),
        ("dot_window(2,a(2,2),1,y(2),1)", "dot_window(2,a(2,3),1,y(2),1)", "out of bounds"),
        ("dot_window(2,a(2,2),1,y(2),1)", "dot_window(2,a(2,2),1,y(2),2)", ""),
        ("y(2),1)", "(y(2)),1)", ""),
    ):
        src.write_text(fixture.replace(old,new,1))
        f=run(args.candidate,str(src))
        assert f.returncode!=0 and message in f.stderr and not f.stdout,(old,new,f)
