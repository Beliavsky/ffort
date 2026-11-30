"""Check omitted-INTENT ranked solve forwarding and readonly inputs."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument('--candidate', type=Path, required=True)
parser.add_argument('--gnu', type=Path, required=True)
opts = parser.parse_args()
ffort = opts.candidate.resolve()
gnu = opts.gnu.resolve()
fixture = Path(__file__).with_name('test.f90').read_text()
expected = [-3, 0, 12, 1, -2, 3, -6, -3, 51, 91, 92, 93]

def run(args, root):
    return subprocess.run(args, cwd=root, capture_output=True, text=True, timeout=45)

with tempfile.TemporaryDirectory() as root:
    d = Path(root)
    for name, src, reference in [
        ('solve', fixture, expected),
        ('tail', fixture.replace('x(3),y(3)','x(5),y(3)')
          .replace('call double_solve(3','x(4:5)=[700d0,800d0]\ncall double_solve(3'),
          expected[:6]+[700,800]+expected[6:]),
        ('empty', fixture.replace('solve(3,','solve(0,').replace('print *, y','print *, b')
          .replace('print *, x, b,','print *, b,'), [-6,-3,51,-6,-3,51,91,92,93]),
    ]:
        f = d / (name + '.f90')
        f.write_text(src)
        p = run([gnu, '-std=f2018', '-fcheck=all', f, '-o', d/'native'], d)
        assert p.returncode == 0, (name, p.stderr)
        p = run([d/'native'], d)
        assert p.returncode == 0, (name, p.stderr)
        got = list(map(float,p.stdout.split()))
        assert got == reference, (name, got)
        p = run([ffort, '--check', f], d)
        assert p.returncode == 0, (name, p.stdout, p.stderr)
        p = run([ffort, f], d)
        assert p.returncode == 0, (name, p.stdout, p.stderr)
        assert list(map(float,p.stdout.split())) == reference, (name, p.stdout)
    for name, source, diagnostic in [
        ('alias', fixture.replace('solve(n,a,(x),x)', 'solve(n,a,x,x)'), 'External CALL'),
        ('readonly', fixture.replace('do i=1,n', 'b(1)=999d0\ndo i=1,n'), 'INTENT'),
        ('undefined_value', fixture.replace('print *, y','')
          .replace('do i=1,n', 'do i=1,n-1'), 'undefined array element in parenthesized solve input'),
        ('extent', fixture.replace('solve(3,a,b,y)', 'solve(4,a,b,y)'), 'fewer elements'),
    ]:
        f = d / (name + '.f90')
        f.write_text(source)
        p = run([ffort, f], d)
        assert p.returncode != 0 and diagnostic.lower() in (p.stdout+p.stderr).lower(), (name, p.stdout, p.stderr)
print('PASS legacy triangular solves and guarded forwarding')
