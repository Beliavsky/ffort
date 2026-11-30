"""Checked differential tests for direct USE of module REAL workspace."""
import argparse
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--gnu", type=Path, required=True)
    a = p.parse_args()
    source = (HERE / "resize.f90").read_text()
    # Also verify the same backing and shape for kind 8 (do not change
    # any ownership, assignment or descriptor proof for kind 4).
    double_precision = source.replace("real, allocatable", "real(kind=8), allocatable")
    bare = source.replace("use sample_path, only: points, states", "use sample_path")
    constants = """module sample_constants
    implicit none
    integer, parameter :: single_kind=kind(0.0)
end module
"""
    shared = (constants + bare.replace("module sample_path\n","module sample_path\n    use sample_constants\n",1)
              .replace("subroutine store_path(nrow,npoint)\n",
                       "subroutine store_path(nrow,npoint)\n    use sample_constants\n",1))
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        path = root / "case.f90"
        exe = root / "reference"
        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=20)
        for name, code in (("single",source),("double",double_precision),("bare",bare),("shared_constants",shared)):
            path.write_text(code)
            a0 = run(a.gnu, "-O0", "-fcheck=all", path, "-o", exe)
            assert a0.returncode == 0, (name, a0.stderr)
            ref, check, tested = run(exe), run(a.candidate, "--check", path), run(a.candidate, path)
            assert ref.returncode == check.returncode == tested.returncode == 0, (name, ref, check, tested)
            assert ref.stdout == tested.stdout, (name, ref.stdout, tested.stdout)
            assert tested.stdout == b"  42.00  42.00\n  33.00  33.00  33.00\n"
        rejects = {
            "not_public": source.replace("real, allocatable","real, private, allocatable"),
            "target_exception": source.replace("real, allocatable","real, target, allocatable"),
            "not_real": source.replace("real, allocatable","integer, allocatable"),
            "rank3": source.replace("states(:,:)","states(:,:,:)"),
            "nonlocal_use": source.replace("only: points, states","only: points, states, misspelled"),
            "untracked_reexport": shared.replace("subroutine store_path(nrow,npoint)\n    use sample_constants",
                                                 "subroutine store_path(nrow,npoint)"),
            "bare_unsupported_data": bare.replace("real, allocatable :: points(:), states(:,:)",
                                                   "integer :: extra\n    real, allocatable :: points(:), states(:,:)"),
        }
        for name, code in rejects.items():
            path.write_text(code)
            check = run(a.candidate, "--check", path)
            assert check.returncode == 1 and b"Backtrace" not in check.stderr, (name, check)
        capacity = source.replace("call store_path(2,4)", "call store_path(9,100001)")
        path.write_text(capacity)
        check, overflow = run(a.candidate, "--check", path), run(a.candidate, path)
        assert check.returncode == 0, check
        assert overflow.returncode == 2 and b"total array element limit exceeded" in overflow.stderr, overflow
        print("4 GNU matches, 7 scope/type rejections and shared allocation capacity check")
if __name__ == "__main__":
    main()
