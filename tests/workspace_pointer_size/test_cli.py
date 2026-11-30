"""Validate bounded workspace allocation using live SIZE inquiries."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
folder = Path(__file__).resolve().parent
module = folder.joinpath("path.f90").read_text(encoding="ascii")
standalone = folder.parent.joinpath("standalone_module_pointer_workspace/path.f90").read_text(encoding="ascii")
standalone = standalone.replace("allocate(points(n), states(2,n))",
                                "allocate(points(n))\n        allocate(states(2,size(points)))")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "allocation.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    for source in (module, standalone):
        path.write_text(source, encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert built.returncode == 0, built
        g = run("./gnu")
        f = run(args.candidate, path)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)

    # An array's missing association still makes its shape unavailable.
    bad = module.replace("        allocate(points(n))\n", "")
    path.write_text(bad, encoding="ascii")
    f = run(args.candidate, path)
    assert f.returncode != 0 and not f.stdout, f
    assert any(word in f.stderr.lower() for word in ("associat", "allocat", "descriptor")), f

    # The allocation must not query the very object it is creating.
    bad = module.replace("size(initial),size(points)", "size(states),size(points)")
    path.write_text(bad, encoding="ascii")
    f = run(args.candidate, "--check", path)
    assert f.returncode != 0 and "allocation" in f.stderr.lower(), f

    # The checked product limit still applies after the bound expressions run.
    bad = module.replace("a(3)", "a(10000)").replace("store_path(a,2)", "store_path(a,10000)")
    path.write_text(bad, encoding="ascii")
    f = run(args.candidate, path)
    assert f.returncode != 0 and not f.stdout and "limit" in f.stderr.lower(), f
