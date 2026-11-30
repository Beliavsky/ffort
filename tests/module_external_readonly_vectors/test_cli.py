"""Use a rank-one assumed-shape input only through a matching module interface."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as dirname:
    wd = Path(dirname)
    path, exe = wd / "case.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    for text, expected in (
        (source, "2 15.0\n"),
        (source.replace("use sample_api", "use sample_api, only: combine"), "2 15.0\n"),
        (source.replace("call combine(x(1:5:2),y(5:1:-2),i,total)",
                        "call combine(out=total, position=i, right=y, left=x)"), "2 19.0\n"),
    ):
        path.write_text(text)
        c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
        assert c.returncode == 0, c
        f, g = run(ff, path), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == expected, (f, g)
    for bad in (
        source.replace("    use sample_api\n", ""),
        source.replace("    use sample_api\n", "    use sample_api, only:\n"),
        source.replace("            real, dimension(:), intent(in) :: left,right",
                       "            real, intent(in) :: left(:),right(*)", 1),
        source.replace("            real, dimension(:), intent(in) :: left,right",
                       "            real, dimension(:), intent(inout) :: left,right", 1),
        source.replace("call combine(x(1:5:2)", "call combine(x(1)"),
        source.replace("call combine(x(1:5:2),y(5:1:-2),i,total)",
                       "call combine(x,y,i,x(1))"),
    ):
        path.write_text(bad)
        assert run(ff, "--check", path).returncode == 1
print("PASS exact explicit module interface, readonly sections, scalar writes and keyword order")
