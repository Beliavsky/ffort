"""Compare five unchanged rank-one and rank-two resize routines extracted from your NR F90 ZIP."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile
from nr90_reference import abort_markers, extract

DRIVER = """program compare
    use nrutil, only: reallocate_rv,reallocate_iv,reallocate_hv,reallocate_im,reallocate_rm
    implicit none
    real, pointer :: r(:), dest(:)
    integer, pointer :: i(:)
    character(1), pointer :: h(:), hc(:)
    integer, pointer :: iv(:,:)
    real, pointer :: rv(:,:)
    integer :: istat
    nullify(r)
    nullify(i)
    nullify(dest)
    r=>reallocate_rv(r,3)
    r=[3.0,5.0,7.0]
    r=>reallocate_rv(r,5)
    if(any(r(1:3)/=[3.0,5.0,7.0])) error stop 1
    r(4:5)=[9.0,11.0]
    dest=>reallocate_rv(r,2)
    if(associated(r).or..not.associated(dest)) error stop 2
    print '(2f8.2)',dest
    dest=>reallocate_rv(dest,0)
    if(.not.associated(dest).or.size(dest)/=0) error stop 3
    deallocate(dest)
    i=>reallocate_iv(i,2)
    i=[13,17]
    i=>reallocate_iv(i,3)
    i(3)=19
    print '(3i5)',i
    deallocate(i)
    nullify(h)
    nullify(hc)
    h=>reallocate_hv(h,4)
    h(1)='A'
    h(2)=' '
    h(3)=achar(0)
    h(4)='z'
    h=>reallocate_hv(h,6)
    if(size(h)/=6.or.len(h)/=1) error stop 4
    print '(4i5)',iachar(h(1)),iachar(h(2)),iachar(h(3)),iachar(h(4))
    hc=>reallocate_hv(h,3)
    if(associated(h).or..not.associated(hc)) error stop 5
    if(hc(1)/='A'.or.hc(2)/=' '.or.iachar(hc(3))/=0) error stop 6
    hc=>reallocate_hv(hc,0)
    if(.not.associated(hc).or.associated(hc,hc).or.size(hc)/=0.or.len(hc)/=1) error stop 7
    deallocate(hc,stat=istat)
    if(istat/=0.or.associated(hc)) error stop 8
    nullify(iv)
    nullify(rv)
    iv => reallocate_im(iv,2,3)
    iv = reshape([11,12,21,22,31,32],[2,3])
    iv => reallocate_im(iv,3,2)
    iv(3,:) = 99
    print '(6i5)', iv
    iv => reallocate_im(iv,0,2)
    if (.not.associated(iv)) error stop 'unassociated'
    print '(2i5)', size(iv,1),size(iv,2)
    iv => reallocate_im(iv,3,0)
    if (.not.associated(iv)) error stop 'unassociated'
    print '(2i5)', size(iv,1),size(iv,2)
    deallocate(iv)
    rv => reallocate_rm(rv,2,3)
    rv = reshape([11.,12.,21.,22.,31.,32.],[2,3])
    rv => reallocate_rm(rv,3,2)
    rv(3,:) = 99
    print '(6f7.1)', rv
    rv => reallocate_rm(rv,0,2)
    if (.not.associated(rv)) error stop 'unassociated'
    print '(2i5)', size(rv,1),size(rv,2)
    rv => reallocate_rm(rv,3,0)
    if (.not.associated(rv)) error stop 'unassociated'
    print '(2i5)', size(rv,1),size(rv,2)
    deallocate(rv)
end program
"""


def original_procedure(source, name):
    ident = name.encode("ascii")
    start = rb"(?ims)^[ \t]*(FUNCTION|SUBROUTINE)[ \t]+" + ident
    end = rb"^[ \t]*END[ \t]+\1[ \t]+" + ident + rb"[ \t]*\r?\n"
    matches = list(re.finditer(start + rb"\(.*?" + end, source))
    if len(matches) != 1:
        raise ValueError(f"expected exactly one original definition for {name}")
    return matches[0][0]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", default="gfortran")
    p.add_argument("--whole-module", action="store_true", help="Use the complete untouched nrutil module")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-resize-") as temp:
        root = Path(temp)
        extract(a.archive.resolve(), root)
        recipes = root / "f90/recipes"
        source = (recipes / "nrutil.f90").read_bytes()
        narrowed = root / "nrutil_slice.f90"
        narrowed.write_bytes(
            b"module nrutil\nuse nrtype\nimplicit none\ncontains\n"
            + b"".join(original_procedure(source, n) for n in ("reallocate_rv", "reallocate_iv", "reallocate_hv", "reallocate_im", "reallocate_rm", "nrerror"))
            + b"end module nrutil\n"
        )
        driver = root / "cases.f90"
        driver.write_text(DRIVER, encoding="ascii")
        case = (recipes / "nrtype.f90", recipes / "nrutil.f90" if a.whole_module else narrowed, driver)
        exe = root / "reference.exe"
        def run(*argv):
            return subprocess.run(argv, capture_output=True, cwd=root, timeout=30)
        built = run(a.gnu, "-std=legacy", "-fcheck=all", *case, "-o", exe)
        if built.returncode:
            p.exit(1, built.stderr.decode(errors="replace"))
        expected, actual = run(exe), run(a.candidate.resolve(), *case)
        if (expected.returncode or actual.returncode or expected.stdout != actual.stdout
                or abort_markers(expected.stdout, expected.stderr, actual.stdout, actual.stderr)
                or actual.stdout.split() != [
                    b"3.00", b"5.00", b"13", b"17", b"19", b"65", b"32", b"0", b"122",
                    b"11", b"12", b"99", b"21", b"22", b"99", b"0", b"2", b"3", b"0",
                    b"11.0", b"12.0", b"99.0", b"21.0", b"22.0", b"99.0", b"0", b"2", b"3", b"0",
                ]):
            p.exit(1, f"resize differs: GNU={expected!r}, ffort={actual!r}\n")
        cap_case = DRIVER[:DRIVER.index("    r=>reallocate_rv(r,3)")] + """    allocate(r(600000))
    r=>reallocate_rv(r,500000)
    print *, 'AFTER RESIZE'
end program
"""
        driver.write_text(cap_case, encoding="ascii")
        limited = run(a.candidate.resolve(), *case)
        # NR's character STOP exits zero even though its allocation failed.
        if (limited.returncode != 0 or b"AFTER RESIZE" in limited.stdout
                or not abort_markers(limited.stdout, limited.stderr)):
            p.exit(1, f"expected NRERROR when old and new targets exceed the array cap: {limited!r}\n")
        cap_matrix_case = cap_case.replace(
            "    allocate(r(600000))\n    r=>reallocate_rv(r,500000)",
            "    allocate(rv(600,1000))\n    rv=>reallocate_rm(rv,500,1000)",
        )
        driver.write_text(cap_matrix_case, encoding="ascii")
        limited = run(a.candidate.resolve(), *case)
        if (limited.returncode != 0 or b"AFTER RESIZE" in limited.stdout
                or not abort_markers(limited.stdout, limited.stderr)):
            p.exit(1, f"expected NRERROR when two matrix targets exceed the array cap: {limited!r}\n")
        print("PASS all five original resize routines, GNU exact")


if __name__ == "__main__":
    main()
