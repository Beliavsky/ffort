from pathlib import Path
import argparse,subprocess,tempfile
p=argparse.ArgumentParser()
p.add_argument('--candidate',type=lambda s:Path(s).resolve(),required=True)
p.add_argument('--gnu',type=lambda s:Path(s).resolve(),required=True)
a=p.parse_args()
source=Path(__file__).with_name('witness.f90').read_text()
with tempfile.TemporaryDirectory() as d:
    cwd=Path(d)
    (cwd/'witness.f90').write_text(source)
    def run(argv):
        return subprocess.run(argv,cwd=cwd,capture_output=True,timeout=30)
    g=run([a.gnu,'-std=f2018','-pedantic-errors','-fcheck=all','witness.f90','-o','native'])
    assert g.returncode==0,g
    g=run([cwd/'native']); assert g.returncode==0 and g.stdout==b'237\n',g
    f=run([a.candidate,'--check','witness.f90']); assert f.returncode==0,f
    f=run([a.candidate,'witness.f90']); assert f.returncode==0 and f.stdout==g.stdout,f
    too_short=source.replace('allocate(a(10:12))','allocate(a(10:10))').replace('  a(11)%key=3\n','').replace('  a(11)%weight=7\n','').replace('  a(12)%key=9\n','')
    (cwd/'short.f90').write_text(too_short)
    f=run([a.candidate,'short.f90']); assert f.returncode==2 and not f.stdout and b'fewer elements' in f.stderr,f
    section=source.replace('pick(a)','pick(a(10:11))')
    (cwd/'section.f90').write_text(section)
    f=run([a.candidate,'--check','section.f90']); assert f.returncode==1,f
print('strict-GNU and interpreter prefix/rebase parity, short actual and section fence')
