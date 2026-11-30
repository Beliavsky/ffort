"""Check single-slot scalar INTEGER blank COMMON with distinct local names."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "witness.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=30)

    for text in (source, source.replace("common hidden_counter", "common // hidden_counter")):
        path.write_text(text, encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert built.returncode == 0, built
        g = run("./gnu")
        f = run(args.candidate, path)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g,f)
        assert f.stdout.split() == ["7", "8"], f

    for text in (
        source.replace("integer :: local_counter", "integer(kind=8) :: local_counter"),
        source.replace("integer :: main_counter", "integer :: main_counter, second")
              .replace("common main_counter", "common main_counter, second"),
        source.replace("common main_counter", "common /named/ main_counter"),
        source.replace("call increase(2)", "call increase(main_counter)"),
    ):
        path.write_text(text, encoding="ascii")
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0 and not f.stdout, f

    path.write_text(source.replace("    main_counter=4\n",""), encoding="ascii")
    f = run(args.candidate, path)
    assert f.returncode != 0 and not f.stdout and "uninitialized" in f.stderr.lower(), f
