"""Check direct external ONLY access to saved rank-one INTEGER pointee data."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("live-pointee.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "live-pointee.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert built.returncode == 0, built
    gnu, ffort = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout == ffort.stdout, (gnu, ffort)
    assert ffort.stdout.split() == ["1", "30"]

    main_reads = (source.replace("use storage, only: finish_state", "use storage, only: finish_state, harvested, input")
                  .replace("    print '(2i4)',first,second",
                           "    print '(2i4)',first,second\n    print '(2i4)',harvested\n    print '(2i4)',input"))
    path.write_text(main_reads, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert built.returncode == 0, built
    gnu, ffort = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == ffort.returncode == 0 and gnu.stdout == ffort.stdout, (gnu, ffort)
    assert ffort.stdout.split() == ["1", "30", "1", "30", "2", "4"]

    expired = (source.replace("    public :: initialized,", "    public :: release_owner, initialized,")
               .replace("end module", "    subroutine release_owner()\n        deallocate(owner)\n    end subroutine\nend module")
               .replace("only: initialized, fill_state, harvested, input",
                        "only: initialized, fill_state, harvested, input, release_owner")
               .replace("    harvested(1:n)=input(1:n)", "    call release_owner()\n    harvested(1:n)=input(1:n)"))
    cases = [
        (expired, "column view is not live"),
        (source.replace("    harvested(1:n)=input(1:n)", "    nullify(input)"), "pointee data only"),
        (source.replace("    harvested(1:n)=input(1:n)", "    deallocate(input)"), "allocation"),
        (source.replace("    harvested(1:n)=input(1:n)", "    harvested=>input"), "saved module integer pointer"),
        (source.replace("    if(initialized==0)call fill_state()", ""), "pointer"),
        (source.replace("public :: initialized,", "public :: owner, initialized,")
         .replace("only: initialized, fill_state, harvested, input", "only: initialized, fill_state, harvested, input, owner"),
         "supported direct public"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        ffort = run(args.candidate, path)
        assert ffort.returncode != 0 and diagnostic in ffort.stderr.lower(), ffort
