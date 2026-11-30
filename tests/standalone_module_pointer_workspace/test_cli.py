"""Compare standalone users of a bare module-owned pointer workspace."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("path.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "path.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    def verify(sources):
        g = run(args.gnu, "-std=f2018", "-fcheck=all", *sources, "-o", "gnu")
        assert g.returncode == 0, g
        g = run("./gnu")
        check = run(args.candidate, "--check", *sources)
        assert check.returncode == 0, check
        f = run(args.candidate, *sources)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
        assert f.stdout.split() == ["2", "2.000", "3.000", "4", "2.000", "3.000"], f

    path.write_text(source, encoding="ascii")
    verify([path])
    constants = """module settings
    integer, parameter :: single=kind(1.0)
    real(single), parameter :: twice=2.0_single
end module
"""
    with_constants = source.replace("module paths\n", "module paths\n    use settings\n", 1)
    with_constants = with_constants.replace("real, pointer", "real(single), pointer")
    with_constants = with_constants.replace("    use paths", "    use settings\n    use paths").replace("scale=2.0", "scale=twice")
    module_and_subs, main = with_constants.split("\nprogram witness\n", 1)
    mod, subroutines = module_and_subs.split("\nsubroutine store_path(n)\n", 1)
    mod_path = Path(temp, "module.f90")
    sub_path = Path(temp, "subroutines.f90")
    main_path = Path(temp, "main.f90")
    mod_path.write_text(constants + mod + "\n", encoding="ascii")
    sub_path.write_text("subroutine store_path(n)\n" + subroutines, encoding="ascii")
    main_path.write_text("program witness\n" + main, encoding="ascii")
    verify([mod_path, sub_path, main_path])

    cases = [
        (source.replace("    real :: scale", "    real, target :: scale"),
         "standalone bare use requires"),
        (source.replace("    real :: scale", "    real :: scale\n    character :: extra"),
         "standalone bare use requires"),
        (source.replace("    call store_path(2)", "    nullify(points)\n    call store_path(2)"),
         "imported module pointer"),
        (source.replace("        points=scale", "        points => states(:,1)"),
         "alias association"),
        (source.replace("    saved_count=0", "    points=1.0\n    saved_count=0"),
         "invalid execution-owned module real pointer storage"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower(), f
