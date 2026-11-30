"""Read-only formatted rank-one reports with a runtime-length title."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("report.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "report.f90")
    fixture.write_text(source)
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "report.f90", "-o", "ref")
    assert result.returncode == 0, result
    ref, ffort = run("./ref"), run(args.candidate, "report.f90")
    assert ref.returncode == ffort.returncode == 0, (ref, ffort)
    assert ref.stdout == ffort.stdout, (ref, ffort)
    assert ffort.stdout.split() == ["integer","vector","1","-2","3","-4","empty"], ffort
    for text in ["  a(1)=42\n", "  title='mutated'\n"]:
        fixture.write_text(source.replace("  if(len_trim(title)>0)", text+"  if(len_trim(title)>0)"))
        ffort = run(args.candidate, "report.f90")
        assert ffort.returncode != 0 and not ffort.stdout, ffort
    fixture.write_text(source.replace("report_values(4,a", "report_values(6,a"))
    ffort = run(args.candidate, "report.f90")
    assert ffort.returncode != 0 and "fewer elements" in ffort.stderr and not ffort.stdout, ffort
