"""Check legacy shape-preserving matrix output dispatch and initialized templates."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine choose_matrix(problem,m,n,c)
  implicit none
  integer :: problem,m,n
  real(8) :: c(m,n)
  if (problem==1) then
    call make_matrix(m,n,c)
  else if (problem==2) then
    call selected_template(m,n,c)
  else
    write(*,'(a,i0)') 'unknown matrix: ',problem
    stop 1
  end if
end subroutine
subroutine make_matrix(m,n,c)
  implicit none
  integer :: m,n,i,j
  real(8) :: c(m,n)
  do i=1,m
    c(i,1)=sin(real(i,kind=8))
    do j=2,n
      c(i,j)=c(i,j-1)*real(j,kind=8)
    end do
  end do
  c(1:m,1:n)=c(1:m,1:n)*sqrt(4d0)
end subroutine
subroutine selected_template(m,n,c)
  implicit none
  integer :: m,n
  real(8) :: c(m,n)
  real(8) :: cached(2,3)=reshape([1d0,2d0,4d0,8d0,16d0,32d0],[2,3])
  call copy_matrix(m,n,cached,c)
end subroutine
subroutine copy_matrix(m,n,a,b)
  implicit none
  integer :: m,n
  real(8) :: a(m,n),b(m,n)
  b(1:m,1:n)=a(1:m,1:n)
end subroutine
program verify
  implicit none
  real(8) :: sample(2,4)
  sample=41d0
  call choose_matrix(1,2,3,sample)
  print '(8f12.6)',sample
  call choose_matrix(2,2,3,sample)
  print '(8f12.6)',sample
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)

    path = Path(tmp, "choose.f90")
    for old, new, status in [("", "", 0), ("choose_matrix(2,", "choose_matrix(3,", 1)]:
        path.write_text(source.replace(old, new, 1) if old else source)
        g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert g.returncode == 0, g
        g, f = run("./gnu"), run(args.candidate, path)
        assert g.returncode == f.returncode == status and g.stdout == f.stdout, (g, f)
        if status == 0:
            assert [float(x) for x in f.stdout.split()[8:]] == [1,2,4,8,16,32,41,41], f
    for old, new in [
        ("call make_matrix(m,n,c)", "call make_matrix(n,m,c)"),
        ("call make_matrix(m,n,c)", "call make_matrix(m,n,(c))"),
        ("  else if (problem", "    problem=2\n  else if (problem"),
        ("call copy_matrix(m,n,cached,c)", "call copy_matrix(m,n,c,c)"),
        ("  b(1:m,1:n)", "  a(1,1)=0d0\n  b(1:m,1:n)"),
    ]:
        path.write_text(source.replace(old, new, 1))
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0, (old, new, f)
