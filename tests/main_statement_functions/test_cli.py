"""Differential tests of named MAIN statement functions and nearby syntax."""
import argparse
import pathlib
import subprocess
import tempfile

GOOD = {
    "binding_and_nested_actual": """program p
implicit none
real :: x, f, g, answer
f(x)=x*x+x
g(x)=sin(x)+cos(x)
answer=f(f(2.0))+g(0.0)
print '(f12.6)', answer
x=4.0
print '(2f12.6)', f(x+1.0), x
end program
""",
    "result_rounding": """program p
implicit none
real(kind=8) :: x, answer
real :: f
f(x)=x**2+x
answer=f(1.23456789123456d0)
print '(f17.14)', answer
end program
""",
    "array_not_function": """program p
implicit none
integer, parameter :: i=2
real :: a(3), x
a(i)=8.0
x=a(i)
print '(f12.6)', x
end program
""",
}

BAD = {
    "wrong_kind": "r=f(1.0d0)",
    "too_many_actuals": "r=f(1.0,2.0)",
    "keyword_actual": "r=f(x=1.0)",
    "data_use": "r=f",
    "assignment_target": "f=4.0",
    "executable_redefinition": "r=0.0\nf(x)=x+3.0",
    "call_statement": "call f(1.0)",
    "array_actual": "r=f(a)",
    "read_target": "read *, f",
}

def run(command, cwd):
    return subprocess.run(command, cwd=cwd, capture_output=True, timeout=20)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--candidate", type=pathlib.Path, required=True)
    p.add_argument("--gnu", type=pathlib.Path, required=True)
    opts = p.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        root = pathlib.Path(temp)
        for name, source in GOOD.items():
            path = root / f"{name}.f90"
            path.write_text(source)
            status = run([opts.candidate, "--check", path], temp)
            assert status.returncode == 0, (name, status.stderr)
            ref = root / "reference"
            build = run([opts.gnu, "-O0", "-fcheck=all", str(path), "-o", ref], temp)
            assert build.returncode == 0, (name, build.stderr)
            gnu, actual = run([ref], temp), run([opts.candidate, path], temp)
            assert gnu.returncode == actual.returncode == 0, (name, gnu.stderr, actual.stderr)
            assert gnu.stdout == actual.stdout, (name, gnu.stdout, actual.stdout)
        for name, stmt in BAD.items():
            path = root / f"{name}.f90"
            path.write_text("program p\nimplicit none\nreal :: f,x,r,a(2)\nf(x)=x+1.0\n" + stmt + "\nend program\n")
            result = run([opts.candidate, "--check", path], temp)
            assert result.returncode == 1 and b"Backtrace" not in result.stderr, (name, result)
    print(f"{len(GOOD)} GNU comparisons and {len(BAD)} source rejections passed")

if __name__ == "__main__":
    main()
