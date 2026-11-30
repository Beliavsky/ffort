"""Named-constant declarations in a retained REPL, through its CLI and native IR API."""
import argparse
import os
import re
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe = args.candidate.resolve()
gnu = args.gnu.resolve()
root = Path(__file__).resolve().parents[2]

def run(source):
    return subprocess.run(
        [exe, "--repl", "--nologo", "--prompt", ""], input=source + ".quit!\n",
        capture_output=True, text=True, timeout=20,
    )

examples = [
    ("2+3\ninteger, parameter :: n = 10\nn\n", ["5", "10"]),
    ("integer, parameter :: base = 10\nbase\n"
     "INTEGER, PARAMETER :: n = base**2 ! inline comment\nn\n"
     "real, parameter :: scale = 0.5\nlogical, parameter :: ready = n==100\n"
     "n*scale, ready\n", ["10", "100", "50.0000000", "T"]),
    ("integer :: k = 3\ninteger :: a(2), i\n"
     "do i=1,2\na(i)=i*k\nend do\nselect case(k)\ncase(3)\na(1)=a(1)+1\n"
     "end select\nprint '(A)', 'ONCE'\nsum(a)\n"
     "integer, parameter :: n = 10\nsum(a)+n, k\n"
     "a(2)=n+a(2)\na, n\n", ["ONCE", "10", "20", "3", "4", "16", "10"]),
    ("complex :: z\nz=(2.0,3.0)\naimag(z)\n"
     "integer, parameter :: n = 10\naimag(z), n\n", ["3.00000000", "3.00000000", "10"]),
]
for source, expected in examples:
    result = run(source)
    assert (result.returncode, result.stderr, result.stdout.split()) == (0, "", expected), result

for invalid in (
    "integer, parameter :: n = k",
    "integer, parameter :: n = 10; print *, 77",
    "integer, parameter :: n = 10, m=20",
    "integer, parameter :: n = 10 &",
    "integer, parameter :: n = 1/0",
    "integer, parameter :: k = 10",
    "integer, parameter :: n =",
):
    result = run("integer :: k\nk=7\n" + invalid + "\nk\ninteger, parameter :: n=10\nn+k\n")
    assert result.stdout.split() == ["7", "17"] and result.stderr.count("<repl>:") == 1, result

if os.name == "posix":
    import pty

    master, slave = pty.openpty()
    try:
        with subprocess.Popen([exe], stdin=slave, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as child:
            os.write(master, (examples[0][0] + ".quit!\n").encode())
            out, err = child.communicate(timeout=20)
        assert child.returncode == 0 and not err, (out, err)
        stamp = (root / "src" / "fi_version.f90").read_text(encoding="ascii")
        version, = re.findall(r"\bcheckpoint_version='(v[1-9][0-9]*)'", stamp)
        assert out.splitlines()[0].startswith(f"FortFront source-buffer REPL {version}."), out
        assert [s.strip() for s in out.split("> ")[1:] if s.strip()] == ["5", "10"], out
    finally:
        os.close(master)
        os.close(slave)

# Run the existing grow-session rigor tests plus the new allocation/remap witness.
mod = next(root.glob("build/*/fi_ir.mod")).parent
archive = next(root.glob("build/*/fortfront-interpreter/libfortfront-interpreter.a"))
with tempfile.TemporaryDirectory() as wd:
    for name in ("scalar_growth", "growth_adversarial", "parameter_growth"):
        native = Path(wd) / name
        subprocess.run([gnu, "-fcheck=bounds", "-I" + str(mod),
                        root / "test" / f"test_repl_{name}.f90", archive, "-o", native],
                       cwd=wd, check=True, timeout=40)
        subprocess.run([native], cwd=wd, check=True, timeout=20)
