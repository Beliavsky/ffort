"""Obsolescent CHARACTER*n declarations follow the ordinary fixed LEN path."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """program star_length
implicit none
character*4 :: word
character * 4, dimension(2) :: names = (/ 'ABLE', 'BAKE' /)
character*0 :: empty
word = 'z'
empty = 'truncated'
write (*,'(3(i0,1x),a,1x,a,1x,a)') len(word),len(names(1)),len(empty),word,names(1),names(2)
end program
"""
with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "star.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    p.write_text(source, encoding="ascii")
    result = run(args.gnu, "-std=legacy", "-fcheck=all", p, "-o", "gnu")
    assert result.returncode == 0, result
    g = run("./gnu")
    f = run(args.candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert g.stdout == "4 4 0 z    ABLE BAKE\n", g

    p.write_text(source.replace("character*4 :: word", "character(len=4) :: word")
                       .replace("character * 4,", "character(4),")
                       .replace("character*0", "character(0)"), encoding="ascii")
    canonical = run(args.candidate, p)
    assert canonical.returncode == 0 and canonical.stdout == f.stdout, (canonical, f)

    for invalid in ("65537", "99999999999999999999999", "1.5", "-1", "4_8", "flag"):
        p.write_text(source.replace("character*4 :: word", f"character*{invalid} :: word"), encoding="ascii")
        f = run(args.candidate, "--check", p)
        expected = "INTEGER literal out of range" if len(invalid) > 20 else "CHARACTER"
        assert f.returncode != 0 and expected in f.stderr and not f.stdout, (invalid, f)
