"""Check that a labeled FORMAT in a loop belongs to its program unit."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("loop_format.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "format.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    for variant in (fixture, fixture.replace("do i=1,2", "i=1\n  do while (i<=2)")
                                    .replace("  end do", "    i=i+1\n  end do")):
        source.write_text(variant)
        ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert ref.returncode == 0, ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout == act.stdout == "value=1\nvalue=2\n", (ref, act)

    source.write_text(fixture.replace("    write(*,910) i", "    goto 910"))
    act = run(candidate, source)
    assert act.returncode != 0 and not act.stdout, act
