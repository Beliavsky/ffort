"""Exactly one checked writable function on a required arithmetic path."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")
store = "k=k+next_bit(seed)*(2**i)"

with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "result.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=30)

    def candidate(code, *flags):
        p.write_text(code, encoding="ascii")
        return run(exe, *flags, p)

    f = candidate(source)
    assert f.returncode == 0 and f.stdout.split() == ["2.200", "2.400", "10", "3"], f
    for opt in ("-O0", "-O3"):
        ref = Path(wd, "reference")
        built = run(gnu, opt, "-std=f2018", "-fcheck=all", p, "-o", ref)
        assert built.returncode == 0, built
        g = run(ref)
        assert g.returncode == 0 and g.stdout == f.stdout, (g, f)

    for wrong in ("k=k+0*next_bit(seed)", "k=next_bit(seed)**0", "k=next_bit(seed)+seed",
                  "k=next_bit(seed)+next_bit(seed)", "k=(next_bit(seed)*65536)*65536", "k=k+next_bit(seed)*x(seed)",
                  "print *, k+next_bit(seed)", "if (k+next_bit(seed)==0) k=1"):
        f = candidate(source.replace(store, wrong), "--check")
        assert f.returncode != 0 and not f.stdout, (wrong, f)

    for wrong, flags in (
        ("k=k+next_bit(seed)*(i-i)", ()),
        ("k=k+next_bit(seed)*((i+65535)*65536)", ("--wrap-int32",)),
    ):
        f = candidate(source.replace(store, wrong), *flags)
        assert f.returncode != 0 and "may be elided" in f.stderr and not f.stdout, (wrong, f)

    independent_index = source.replace("x(i)=x(i)*", "x(i+0)=x(i)*")
    f = candidate(independent_index)
    assert f.returncode == 0 and f.stdout == g.stdout, f

    bad_index = source.replace("x(i)=x(i)*", "x(i+seed)=x(i)*")
    f = candidate(bad_index, "--check")
    assert f.returncode != 0 and not f.stdout, f
