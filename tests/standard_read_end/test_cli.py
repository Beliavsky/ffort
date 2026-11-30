"""Read stdin to a forward top-level END label without corrupting loops."""
import argparse
from pathlib import Path
import subprocess
import tempfile

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("--candidate", type=Path, required=True)
cli.add_argument("--gnu", type=Path, required=True)
args = cli.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f = wd / "source.f90"
    exe = wd / "reference.exe"

    def run(*argv, data=""):
        return subprocess.run(argv, input=data, cwd=wd, capture_output=True, text=True, timeout=35)

    def compare(src, data, expected):
        f.write_text(src)
        g = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
        assert g.returncode == 0, g
        r, g = run(ff, f, data=data), run(exe, data=data)
        assert r.returncode == g.returncode == 0, (r, g)
        assert r.stdout.split() == g.stdout.split() == expected, (r, g)

    compare(source, "1 4\n3 1\n", ["2", "0", "DONE", "2"])
    compare(source, "", ["DONE", "0"])
    compare(source, "1 4\n5", ["2", "DONE", "1"])
    nop = source.replace(", iostat=st", "").replace("        if (st /= 0) error stop 2\n", "").replace(
        "    if (st >= 0) error stop 3\n", ""
    )
    compare(nop, "0 0\n", ["0", "DONE", "1"])
    compare(nop.replace("200 write(*, *) 'DONE'", "200 continue"), "0 0\n", ["0", "1"])

    for src in (source, nop):
        f.write_text(src)
        malformed = run(ff, f, data="not an integer\n")
        assert malformed.returncode != 0 and "DONE" not in malformed.stdout, malformed

    for bad in (
        source.replace("    do\n", "    do i = 1, 1\n", 1).replace("do i = a, b", "do result = a, b"),
        source.replace("200 write(*, *) 'DONE'", "    if (count == 0) then\n200 write(*, *) 'DONE'\n    end if"),
        source.replace("200 write(*, *) 'DONE'", "200 write(*, '(a)') 'DONE'"),
        source.replace("200 write", "201 write"),
        source.replace("end=200", "end=200+1"),
        source.replace("end=200, iostat=st) a, b", "end=200, iostat=st)"),
    ):
        f.write_text(bad)
        r = run(ff, "--check", f)
        assert r.returncode == 1 and "Backtrace" not in r.stderr, r
print("PASS standard-input END, short final record, labels, nested counted loops, and error guards")
