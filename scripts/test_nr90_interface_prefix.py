"""Check unchanged prefixes of the NR external interface module without invoking them."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", default="gfortran")
    p.add_argument("--extended", action="store_true", help="Also check fixed array and named generic declarations")
    p.add_argument("--callbacks", action="store_true", help="Extend the prefix through CHEBFT")
    p.add_argument("--attributes", action="store_true", help="Extend the prefix through IGRAY")
    p.add_argument("--recursive", action="store_true", help="Extend the prefix through INDEXX")
    p.add_argument("--extents", action="store_true", help="Extend the prefix through INTERP")
    p.add_argument("--nested", action="store_true", help="Extend the prefix through ODEINT")
    p.add_argument("--whole", action="store_true", help="Check all of the unchanged NR module")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-interface-prefix-") as temp:
        root = Path(temp)
        extract(a.archive.resolve(), root)
        recipes = root / "f90/recipes"
        raw = (recipes / "nr.f90").read_bytes()
        end = re.search(rb"(?im)^[ \t]*END[ \t]+SUBROUTINE[ \t]+banmul[ \t]*\r?\n"
                        rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.extended:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+FUNCTION[ \t]+bico_v[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.callbacks:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+FUNCTION[ \t]+chebft[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.attributes:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+FUNCTION[ \t]+igray[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.recursive:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+SUBROUTINE[ \t]+indexx_i4b[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.extents:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+FUNCTION[ \t]+interp[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if a.nested:
            end = re.search(rb"(?im)^[ \t]*END[ \t]+SUBROUTINE[ \t]+odeint[ \t]*\r?\n"
                            rb"^[ \t]*END[ \t]+INTERFACE[ \t]*\r?\n", raw)
        if not end:
            p.exit(1, "could not identify the untouched AMEBSA-through-BANMUL prefix\n")
        module = root / "interface_prefix.f90"
        module.write_bytes(raw if a.whole else raw[:end.end()] + b"end module nr\n")
        main = root / "driver.f90"
        imported = "amebsa, amoeba, banmul, bcucof, bcuint, bessi, bico" if a.extended else "amebsa, amoeba, banmul"
        if a.callbacks:
            imported += ", brent, broydn, bsstep, chebft"
        if a.attributes:
            imported += ", decchk, fasper, fit, icrc, igray"
        if a.recursive:
            imported += ", index_bypack, indexx"
        if a.extents:
            imported += ", index_bypack, indexx, interp"
        if a.nested:
            imported += ", interp, odeint"
        if a.whole:
            imported += ", interp, odeint, recur1, sprsin"
        main.write_text(f"program check_prefix\nuse nr, only: {imported}\n"
                        "implicit none\nprint '(i4)', 23\nend program\n")
        case = (recipes / "nrtype.f90", module, main)
        exe = root / "reference.exe"

        def run(*argv):
            return subprocess.run(argv, capture_output=True, cwd=root, timeout=35)

        built = run(a.gnu, "-std=legacy", "-fcheck=all", *case, "-o", exe)
        if built.returncode:
            p.exit(1, built.stderr.decode(errors="replace"))
        expected, actual = run(exe), run(a.candidate.resolve(), *case)
        if expected.returncode or actual.returncode or expected.stdout != actual.stdout:
            p.exit(1, f"NR interface prefix differs: GNU={expected!r}, ffort={actual!r}\n")
        last = "INTERP" if a.extents else ("INDEXX" if a.recursive else ("IGRAY" if a.attributes else ("CHEBFT" if a.callbacks else ("BICO" if a.extended else "BANMUL"))))
        if a.nested:
            last = "ODEINT"
        if a.whole:
            print("PASS complete unchanged NR declaration module")
        else:
            print(f"PASS unchanged NR external declarations through {last}")


if __name__ == "__main__":
    main()
