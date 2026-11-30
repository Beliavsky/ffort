"""Report first ffort --check diagnostics for Numerical Recipes F90 drivers.

Takes a user-supplied ZIP; does not include or modify Numerical Recipes code.
This is a common-module compatibility check, not runtime coverage. It does
not automatically prune the archive's shared interface/utility modules.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import tempfile
from zipfile import ZipFile

COMMON = ("nrtype.f90", "nrutil.f90", "nr.f90")
MEMBER = re.compile(r"f90/(recipes|examples)/([a-zA-Z0-9_]+\.f90)")
MAX_SOURCE_BYTES = 16 * 1024 * 1024


def census(archive: Path, candidate: Path, workers: int, timeout: int):
    with tempfile.TemporaryDirectory(prefix="nr90-check-") as tmp:
        root = Path(tmp)
        items = {}
        source_bytes = 0
        with ZipFile(archive) as zipped:
            for entry in zipped.infolist():
                match = MEMBER.fullmatch(entry.filename)
                if not match:
                    continue
                folder, name = match.groups()
                if folder == "recipes" and name not in COMMON:
                    continue
                source_bytes += entry.file_size
                if entry.filename in items or source_bytes > MAX_SOURCE_BYTES:
                    raise ValueError("duplicate source member or source size limit exceeded")
                dest = root.joinpath(*PurePosixPath(entry.filename).parts)
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(zipped.read(entry))
                items[entry.filename] = dest
        missing = [name for name in COMMON if f"f90/recipes/{name}" not in items]
        if missing:
            raise ValueError(f"archive is missing: {', '.join(missing)}")
        common = [items[f"f90/recipes/{name}"] for name in COMMON]
        drivers = sorted(p for name, p in items.items() if name.startswith("f90/examples/"))
        if not drivers:
            raise ValueError("archive contains no f90/examples/*.f90 entries")

        def check(path):
            args = [candidate, "--check", *(p.relative_to(root) for p in common), path.relative_to(root)]
            try:
                run = subprocess.run(args, cwd=root, capture_output=True, text=True,
                                     encoding="utf-8", errors="replace", timeout=timeout)
                diagnostic = (run.stderr or run.stdout).splitlines()
                return path.name, {"exit": run.returncode, "first_diagnostic": diagnostic[0] if diagnostic else ""}
            except subprocess.TimeoutExpired:
                return path.name, {"exit": 124, "first_diagnostic": f"Timed out after {timeout} seconds"}

        with ThreadPoolExecutor(max_workers=workers) as pool:
            return dict(pool.map(check, drivers))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="user-supplied Numerical Recipes archive ZIP")
    parser.add_argument("--candidate", type=Path, required=True, help="path to the ffort executable")
    parser.add_argument("--json", type=Path, help="write detailed per-example first diagnostic")
    parser.add_argument("--workers", type=int, choices=range(1, 9), default=2)
    parser.add_argument("--timeout", type=int, default=40)
    args = parser.parse_args()
    if args.timeout < 1:
        parser.error("--timeout must be positive")
    try:
        results = census(args.archive.resolve(), args.candidate.resolve(), args.workers, args.timeout)
    except (ValueError, OSError) as exc:
        parser.exit(2, f"{exc}\n")
    passed = sum(row["exit"] == 0 for row in results.values())
    print(f"ffort --check passed {passed}/{len(results)} Numerical Recipes F90 example entries")
    counts = Counter(row["first_diagnostic"] for row in results.values() if row["exit"])
    for diagnostic, count in counts.most_common():
        print(f"{count:>4}  {diagnostic or '(no diagnostic text)'}")
    if args.json:
        args.json.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
