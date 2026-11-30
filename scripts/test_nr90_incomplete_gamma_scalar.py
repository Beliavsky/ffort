"""Exercise original scalar incomplete-gamma code without bundling the NR archive."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract
from test_nr90_resize import original_procedure


DRIVER = """
program witness
    use nrtype, only: sp
    use nr, only: gser,gcf,gammq
    implicit none
    real(sp) :: series, fraction, zero
    series=gammq(3.0_sp,1.0_sp)
    fraction=gammq(3.0_sp,5.0_sp)
    zero=gser(3.0_sp,0.0_sp)
    if (abs(series-2.5_sp/exp(1.0_sp))>2e-6_sp) error stop 1
    if (abs(fraction-18.5_sp/exp(5.0_sp))>2e-6_sp) error stop 2
    if (abs(gcf(3.0_sp,5.0_sp)-fraction)>2e-6_sp) error stop 3
    if (zero/=0.0_sp) error stop 4
    print '(3f12.6)',series,fraction,zero
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", default="gfortran")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-incomplete-gamma-") as temp:
        wd = Path(temp)
        extract(args.archive.resolve(), wd)
        recipes = wd / "f90/recipes"
        names = ("gammln", "gcf", "gser", "gammq")
        # Keep the exact archived scalar declarations/definitions. This is a
        # deliberately scalar-only harness; it is not a full original driver.
        prototype = (recipes / "nr.f90").read_bytes()
        blocks = []
        for name in names:
            match = re.search(rb"(?im)^[ \t]*interface " + name.encode() +
                              rb"[ \t]*\r?\n(.*?)^[ \t]*end interface[ \t]*\r?\n",
                              prototype, re.S | re.M | re.I)
            if not match:
                raise ValueError(f"missing original interface: {name}")
            blocks.append(b"interface " + name.encode() + b"\n" +
                          original_procedure(match[1], name + "_s") + b"end interface\n")
        mini_module = wd / "nr_scalar.f90"
        mini_module.write_bytes(b"module nr\nimplicit none\n" + b"".join(blocks) + b"end module nr\n")
        bodies = wd / "original_scalar_bodies.f90"
        bodies.write_bytes(b"".join(original_procedure((recipes / (name + ".f90")).read_bytes(), name + "_s")
                                    for name in names))
        probe = wd / "witness.f90"
        probe.write_text(DRIVER, encoding="ascii")
        case = [recipes / "nrtype.f90", recipes / "nrutil.f90", mini_module, bodies, probe]
        exe = wd / "reference.exe"

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=45)

        built = run(args.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *case, "-o", exe)
        assert built.returncode == 0, built
        a, b = run(args.candidate.resolve(), *case), run(exe)
        assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
        # GNU also accepts a supplied GLN at x=0, but the original
        # GSER returns before assigning it. Never read that undefined value.
        probe.write_text(DRIVER.replace("fraction, zero", "fraction, zero, gln").replace(
            "zero=gser(3.0_sp,0.0_sp)", "zero=gser(3.0_sp,0.0_sp,gln)"), encoding="ascii")
        built = run(args.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *case, "-o", exe)
        assert built.returncode == 0, built
        with_output = run(exe)
        assert with_output.returncode == 0 and with_output.stdout == b.stdout, with_output
        denied = run(args.candidate.resolve(), "--check", *case)
        assert denied.returncode == 1 and "Backtrace" not in denied.stderr, denied
        print("PASS exact scalar GAMMQ/GCF/GSER with omitted GLN, both branches and x=0 early return")


if __name__ == "__main__":
    main()
