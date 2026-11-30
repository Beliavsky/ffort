"""Check that a project's vendored FortFront tree exactly matches a known baseline."""
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

parser=ArgumentParser(description=__doc__)
parser.add_argument("--repo", type=Path, default=Path.cwd())
parser.add_argument("--expect", choices=("v851","v438","upstream"), default="v851")
args=parser.parse_args()
root=args.repo.resolve()
manifest=Path(__file__).with_name(f"{args.expect}-vendor.sha256")
expected={name:digest for digest,name in
          (line.split("  ",1) for line in manifest.read_text(encoding="ascii").splitlines())}
found={path.relative_to(root).as_posix():sha256(path.read_bytes()).hexdigest()
       for path in (root/"vendor"/"fortfront").rglob("*") if path.is_file()}
errors=[f"Missing: {name}" for name in sorted(expected.keys()-found.keys())]
errors.extend(f"Extra: {name}" for name in sorted(found.keys()-expected.keys()))
errors.extend(f"Different bytes: {name}" for name in sorted(expected.keys()&found.keys())
              if expected[name]!=found[name])
if errors:
    print("\n".join(errors))
    raise SystemExit(1)
print(f"Exact {args.expect} match: {len(expected)} files")
