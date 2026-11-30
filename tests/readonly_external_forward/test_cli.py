"""Compare an unnamed module-interface call forwarding a read-only vector."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("fixture.f90").read_text()
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        src = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*command):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=45)

        src.write_text(source)
        gnu = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert gnu.returncode == 0, gnu
        gnu = run(exe)
        assert gnu.returncode == 0 and gnu.stdout.split() == [b"-1.500000", b"1.666667"], gnu
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == gnu.stdout, (cand, gnu)
        section_source = source.replace("real :: average, var\n", "real :: average, var\n    integer :: n\n    n = size(values)-1\n")
        for section in ("values(:)", "values(2:4)", "values(1:n)"):
            src.write_text(section_source.replace("get_moments(values, average, var)",
                                                  f"get_moments({section}, average, var)"))
            build = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
            assert build.returncode == 0, build
            ref = run(exe)
            assert ref.returncode == 0, ref
            cand = run(args.candidate.resolve(), src)
            assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        for cmd in ("call get_moments(values, average, average)",
                    "call get_moments(values(1::2), average, var)"):
            src.write_text(source.replace("call get_moments(values, average, var)", cmd))
            cand = run(args.candidate.resolve(), src)
            assert cand.returncode != 0 and not cand.stdout, cand


if __name__ == "__main__":
    main()
