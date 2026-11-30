"""Check three original Numerical Recipes 2.10a ODE examples that call BESSJ."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from nr90_reference import COMMON, SMOKE, extract

DRIVERS = {
    "xrk4": ("rk4.f90",),
    "xmmid": ("mmid.f90",),
    "xrkqs": ("rkck.f90", "rkqs.f90"),
}
BESSEL = ("bessj.f90", "bessj0.f90", "bessj1.f90")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--timeout", type=int, default=120)
    args = parser.parse_args()
    candidate = args.candidate.resolve()
    gnu = shutil.which(args.gnu)
    if not gnu:
        parser.error("gfortran executable not found")
    gnu = Path(gnu).resolve()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        extract(args.archive, root)
        src = root / "f90"
        for name, dependencies in DRIVERS.items():
            run_dir = root / name
            run_dir.mkdir()
            ordered = [src / "recipes" / n for n in COMMON + BESSEL + dependencies]
            ordered.append(src / "examples" / (name + ".f90"))
            ref = run_dir / "reference.exe"
            subprocess.run([gnu, "-O0", "-fcheck=all", *ordered, "-o", ref],
                           cwd=run_dir, check=True, timeout=args.timeout)
            subprocess.run([candidate, "--check", *ordered], cwd=run_dir, check=True, timeout=args.timeout)
            stdin = SMOKE.get(name, "").encode("ascii")
            want = subprocess.run([ref], cwd=run_dir, capture_output=True, input=stdin,
                                  check=True, timeout=args.timeout).stdout
            got = subprocess.run([candidate, *ordered], cwd=run_dir, stdout=subprocess.PIPE,
                                 input=stdin, check=True, timeout=args.timeout).stdout
            if got.replace(b"\r\n", b"\n") != want.replace(b"\r\n", b"\n"):
                raise SystemExit(f"{name}: output differs from checked gfortran")
            print(f"{name}: matched checked gfortran ({len(got)} output bytes)", flush=True)


if __name__ == "__main__":
    main()
