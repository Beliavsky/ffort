"""The release number is compiled in, not read from the executable name."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
stamp = (root / "src" / "fi_version.f90").read_text(encoding="ascii")
version, = re.findall(r"\bcheckpoint_version='(v[1-9][0-9]*)'", stamp)
expected = f"FortFront source-buffer REPL {version}. Enter Fortran body lines; .help for commands."

with tempfile.TemporaryDirectory() as temp:
    wd = Path(temp)
    exe = wd / "ffort.exe"
    shutil.copy2(args.candidate, exe)

    def run(*argv):
        return subprocess.run(
            [exe, *argv], cwd=wd, input=".quit\n", capture_output=True, text=True, timeout=20
        )

    repl = run("--repl")
    assert repl.returncode == 0 and repl.stderr == "", repl
    assert repl.stdout.splitlines()[0] == expected, repl
    quiet = run("--repl", "--nologo")
    assert quiet.returncode == 0 and quiet.stderr == "" and expected not in quiet.stdout, quiet
    reported = run("--version")
    assert reported.returncode == 0 and reported.stderr == "", reported
    assert f"; checkpoint {version};" in reported.stdout, reported

    if os.name == "posix":
        import pty

        master, slave = pty.openpty()
        try:
            with subprocess.Popen([exe], cwd=wd, stdin=slave, stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE, text=True) as interactive:
                os.write(master, b".quit\n")
                stdout, stderr = interactive.communicate(timeout=20)
                assert interactive.returncode == 0 and not stderr, stderr
                assert stdout.splitlines()[0] == expected, stdout
        finally:
            os.close(slave)
            os.close(master)
