"""Exercise checked diagonal matrix kernels without explicit INTENT."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
parts = []
for name, signature, data, body in [
    ("sd_add", "n,a,v", "v", "a(i,i)=v+a(i,i)"),
    ("sd_set", "n,a,v", "v", "a(i,i)=v"),
    ("vd_add", "n,a,v", "v(n)", "a(i,i)=a(i,i)+v(i)"),
    ("vd_set", "n,a,v", "v(n)", "a(i,i)=v(i)"),
    ("vd_get", "n,a,v", "v(n)", "v(i)=a(i,i)"),
    ("vd_build", "n,v,a", "v(n)", "a(i,i)=v(i)"),
]:
    fill = "  a(1:n,1:n)=0d0\n" if name=="vd_build" else ""
    parts.append(f"""subroutine {name}({signature})
  implicit none
  integer :: n,i
  real(8) :: a(n,n),{data}
{fill}  do i=1,n
    {body}
  end do
end subroutine
""")
source = "".join(parts)+"""program main
  implicit none
  real(8) :: a(2,3), v(3), x(3)
  a=reshape([1d0,2d0,3d0,4d0,-99d0,-99d0],[2,3])
  v=[7d0,8d0,99d0]
  x=-88d0
  call sd_add(2,a,4d0)
  call vd_add(2,a,v)
  call vd_get(2,a,x)
  write(*,'(3g14.6)') x
  write(*,'(2g14.6)') a
  call sd_set(2,a,-0.5d0)
  write(*,'(2g14.6)') a
  call vd_set(2,a,v)
  write(*,'(2g14.6)') a
  call vd_build(2,v,a)
  call vd_build(0,v,a)
  call vd_get(0,a,x)
  write(*,'(2g14.6)') a
  write(*,'(3g14.6)') x,v
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "diag.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0 and ff.stdout == ref.stdout, (ref,ff)
    vals = list(map(float,ff.stdout.split()))
    assert vals[:9] == [12,16,-88,12,2,3,16,-99,-99]
    assert vals[-12:] == [7,0,0,8,-99,-99,12,16,-88,7,8,99]
    for old,new in [
        ("v+a(i,i)", "v+a(i,1)"),
        ("a(1:n,1:n)=0d0", "a(1:n,1:n)=2d0"),
        ("    a(i,i)=v+a", "    n=n+1\n    a(i,i)=v+a"),
        ("call vd_get(2,a,x)", "call vd_get(2,a,(x))"),
        ("call vd_get(2,a,x)", "call vd_get(2,a,a)"),
        ("call vd_build(2,v,a)", "call vd_build(2,v,(a))"),
    ]:
        fixture.write_text(source.replace(old,new,1))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)

    # Another checked lane can accept ordinary off-diagonal indexing.
    # With these extents the final index still has to fail at runtime.
    fixture.write_text(source.replace("    v(i)=a(i,i)", "    v(i)=a(i,i+1)", 1))
    ff = run(args.candidate, fixture)
    assert ff.returncode != 0 and not ff.stdout and "bound" in ff.stderr.lower(), ff
