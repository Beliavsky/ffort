"""Check a typed scoped call with an owned fixed square scratch matrix."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument('--candidate', type=Path, required=True)
parser.add_argument('--gnu', type=Path, required=True)
args = parser.parse_args()
fixture = Path(__file__).with_name('test.f90').read_text()

def run(args, root):
    return subprocess.run(args, cwd=root, capture_output=True, text=True, timeout=45)

with tempfile.TemporaryDirectory() as root:
    d = Path(root)
    src = d/'demo.f90'
    src.write_text(fixture)
    p = run([args.gnu.resolve(), '-std=f2018', '-fcheck=all', src, '-o', d/'native'], d)
    assert p.returncode == 0, p.stderr
    p = run([d/'native'], d)
    assert p.returncode == 0 and list(map(float,p.stdout.split())) == [13,1,2], (p.stdout,p.stderr)
    ffort = args.candidate.resolve()
    for flags in [("--check",), ()]:
        p = run([ffort,*flags,src], d)
        assert p.returncode == 0, (p.stdout,p.stderr)
        if not flags:
            assert list(map(float,p.stdout.split())) == [13,1,2], p.stdout
    for label, variant in [
        ('wrong_shape',fixture.replace('b(2,2),det2','b(3,3),det2')),
        ('target_mutates',fixture.replace('    det2=a(1,1)', '    a(1,1)=123d0\n    det2=a(1,1)')),
        ('name_as_data',fixture.replace('    det3=0d0','    det2=0d0\n    det3=0d0')),
    ]:
        src.write_text(variant)
        p=run([ffort,'--check',src],d)
        assert p.returncode!=0 and p.stderr, (label,p.stdout,p.stderr)
print('PASS scoped readonly fixed square call')
