"""Fixed rank-one declarations after a retained REPL query or statement."""
import argparse
import os
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe = args.candidate.resolve()
gnu = args.gnu.resolve()
root = Path(__file__).resolve().parents[2]

exact = (
    "integer, parameter :: n = 10\nn\nreal :: x(n)\n"
    "size(x)\nx = 2.0\nsum(x)/n\n"
)

def run(source):
    return subprocess.run([exe, "--repl", "--nologo", "--prompt", ""],
                          input=source + ".quit!\n", capture_output=True, text=True, timeout=20)

r = run(exact)
assert (r.returncode, r.stderr) == (0, ""), r
assert [float(x) for x in r.stdout.split()] == [10, 10, 2], r

r = run("integer :: k, old(2)\nk=7\nold(1)=4\nprint '(A)', 'ONCE'\n"
        "integer, parameter :: hi = 2\n"
        "INTEGER :: a(-hi:(hi+1)) ! bounds\n"
        "logical :: mask(0:hi)\n"
        "integer :: empty(1:0)\n"
        "a=-3\na(-hi)=9\nmask=.true.\n"
        "size(a), a(-hi), mask(hi), size(empty), old(1), k\n")
assert (r.returncode, r.stderr, r.stdout.split()) == (0, "", ["ONCE","6","9","T","0","4","7"]), r

r = run("integer, parameter :: n = 10**4\nn\nreal :: x(n)\n"
        "call random_number(x)\nsum(x)/n\n")
assert (r.returncode, r.stderr) == (0, ""), r
count, mean = (float(x) for x in r.stdout.split())
assert count == 10_000 and 0.0 <= mean <= 1.0, r

for invalid in ("real :: x(k)", "real :: x(100001)", "real :: x(2,2)",
                "real :: x(2), y(3)", "real :: x(2) = 1.0", "real :: x(2) &",
                "real :: x(2); print *, 999", "real :: x(1/0)", "real :: k(2)"):
    r = run("integer :: k\nk=7\n" + invalid + "\nk\nreal :: x(2)\nsize(x)\n")
    assert r.stderr.count("<repl>:") == 1 and r.stdout.split() == ["7", "2"], r

if os.name == "posix":
    import pty

    master, slave = pty.openpty()
    try:
        with subprocess.Popen([exe], stdin=slave, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as child:
            os.write(master, (exact + ".quit!\n").encode())
            out, err = child.communicate(timeout=20)
        assert child.returncode == 0 and not err and out.startswith("FortFront source-buffer REPL v"), (out, err)
        assert [float(s) for s in out.split("> ")[1:] if s.strip()] == [10, 10, 2], out
    finally:
        os.close(master)
        os.close(slave)

mod = next(root.glob("build/*/fi_ir.mod")).parent
archive = next(root.glob("build/*/fortfront-interpreter/libfortfront-interpreter.a"))
with tempfile.TemporaryDirectory() as directory:
    for name in ("growth_source", "array_growth"):
        native = Path(directory) / name
        subprocess.run([gnu, "-fcheck=bounds", "-I" + str(mod),
                        root / "test" / f"test_repl_{name}.f90", archive, "-o", native],
                       cwd=directory, check=True, timeout=40)
        subprocess.run([native], cwd=directory, check=True, timeout=20)
