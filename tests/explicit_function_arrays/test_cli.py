"""End-to-end explicit-shape FUNCTION arguments."""
from pathlib import Path
import re
import subprocess
import sys

here = Path(__file__).resolve().parent
ffort = str(Path(sys.argv[1]).resolve())
cases = {
    "mixed_omitted": "mixed ok",
    "module_many": "many ok",
    "external_many": "many ok",
    "section_result": "sections ok",
    "derived_return": "record result ok",
    "external_annotated": "external section ok",
    "reject_short": None,
    "reject_escape": None,
    "reject_write": None,
}
for name, expected in cases.items():
    case = here / (name + ".f90")
    result = subprocess.run([ffort, str(case)], capture_output=True, text=True, timeout=30)
    if expected is not None:
        assert result.returncode == 0 and result.stdout.strip() == expected, (name, result)
    else:
        assert result.returncode != 0 and re.search(
            r"read-only body|cannot.*INTENT|requires.*INTENT|[Ww]ritable dummy|fewer elements",
            result.stderr), (name, result)
    print("PASS:", name, flush=True)
