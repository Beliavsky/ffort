"""Check whole-dummy forwarding and detached copyout into a section."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--gnu", required=True)
    cli.add_argument("--candidate", required=True, type=Path)
    args = cli.parse_args()
    source = Path(__file__).with_name("fixture.f90").read_text()
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        src = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*argv):
            return subprocess.run(argv, cwd=root, capture_output=True, timeout=60)

        src.write_text(source)
        b = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert b.returncode == 0, b
        ref = run(exe)
        assert ref.returncode == 0 and ref.stdout.split() == b"99.00 5.00 1.00 15.00 3.00 88.00".split()
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        for source_bad in (source.replace("call modify(x)", "call modify((x))"),
                           source.replace("call modify(x)", "call modify(x(2:))"),
                           source.replace("subroutine outer(x)\n            real, dimension(:), intent(inout)",
                                          "subroutine outer(x)\n            real, dimension(:), intent(in)")
                                 .replace("intent(inout) :: x\n    x = x + 1.0", "intent(in) :: x")
                                 .replace("    x = x - 3.0\n", "")):
            src.write_text(source_bad)
            cand = run(args.candidate.resolve(), "--check", src)
            assert cand.returncode == 1 and not cand.stdout, cand


if __name__ == "__main__":
    main()
