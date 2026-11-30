"""Build, run, and map Numerical Recipes F90 examples from their original ZIP.

Use only a trusted archive: gfortran creates native executables, which this
script runs with stdin at EOF by default. It works in temporary directories,
does not alter the archive, and never embeds recipe source or output files.
Requires GNU Fortran, GNU ld (link map format), and ar from its toolchain.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

MEMBER = re.compile(r"f90/(recipes|examples|data)/([a-zA-Z0-9_]+\.(?:f90|DAT))")
MODULE = re.compile(r"^\s*module[ \t]+(?!procedure\b)([\w]+)", re.I | re.M)
USE = re.compile(r"(?:^|;)\s*use[ \t]+([\w]+)", re.I | re.M)
LIBRARY_MEMBER = re.compile(r"^[^\n]*?recipes\.a\(([\w]+)\.o\)\s", re.M)
RESOURCE = re.compile(r"\bfile\s*=\s*['\"]([a-zA-Z0-9_]+\.DAT)['\"]", re.I)
COMMON = ("nrtype.f90", "nrutil.f90", "nr.f90")
FLAGS = ["-std=legacy", "-O0", "-fcheck=bounds", "-fwrapv"]
SOURCE_LIMIT = 16 * 1024 * 1024
MAX_LOG = 2 * 1024 * 1024

# Original smoke inputs (not book source or data). Each numerical prompt gets
# one representative set of values, followed by the driver's exit sentinel
# or EOF. Page-pause records use blank lines.
SMOKE = {
    "xbnldev": "5\n-1\n", "xgamdev": "3\n-1\n", "xpoidev": "5\n-1\n",
    "xdf1dim": "1 1 1\n-1 2\n0 0\n", "xf1dim": "1 1 1\n-1 2\n0 0\n",
    "xdftint": "0 1\n0 1\n1\n", "xeulsum": "12\n0\n",
    "xflmoon": "12 15 1992\n", "xjulday": "12 15 1992\n-1 0 0\n",
    "xmiser": "-7\n256 2 0.1 0.1 1\n", "xpolint": "5\n\n\n",
    "xscrsho": "-1 2\n0 0\n", "xsphfpt": "0 1 1\n0 0 999\n",
    "xgauher": "5\n", "xgaujac": "5\n", "xgaulag": "5\n", "xorthog": "5\n", "xpade": "3\n",
}
for _name in ("xchder", "xchebev", "xchebft", "xchebpc", "xchint", "xpcshft"):
    SMOKE[_name] = "8\n0\n"
for _name in ("xcosft1", "xcosft2", "xrealft", "xsinft"):
    SMOKE[_name] = "8\n\n0\n"
for _name in (
    "xcovsrt", "xddpoly", "xfour1", "xgaussj", "xjacobi", "xkendl2",
    "xlfit", "xlinbcg", "xlubksb", "xludcmp", "xmmid", "xmnewt", "xmrqmin",
    "xpolcoe", "xpolcof", "xqrdcmp", "xqrsolv", "xqrupdt", "xrank", "xsort2",
    "xsplint", "xsvbksb", "xsvdcmp", "xtqli", "xtridag", "xtwofft",
):
    SMOKE[_name] = "\n" * 128


def extract(archive, root):
    total = 0
    seen = set()
    with ZipFile(archive) as zipped:
        for entry in zipped.infolist():
            if not MEMBER.fullmatch(entry.filename):
                continue
            total += entry.file_size
            if total > SOURCE_LIMIT or entry.filename in seen:
                raise ValueError("duplicate archive entry or archive contents exceed the size limit")
            seen.add(entry.filename)
            dest = root / entry.filename
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(zipped.read(entry))


EOF_LABEL_CASES = {"xgauher": 99, "xgaujac": 99, "xgaulag": 99, "xorthog": 999, "xpade": 999}


def relocate_eof_label(path):
    """Move a known END= label before CONTAINS in a temporary driver copy."""
    label = EOF_LABEL_CASES.get(path.stem)
    if label is None:
        return False
    source = path.read_bytes()
    number = str(label).encode("ascii")
    name = path.stem.encode("ascii")
    end = re.compile(rb"(?im)^" + number + rb"([ \t]+END[ \t]+PROGRAM[ \t]+" + name + rb"[ \t]*\r?$)")
    branch = re.compile(rb"(?im)^[ \t]*READ[ \t]*\([^\n\r]*\bEND[ \t]*=[ \t]*" + number + rb"\b")
    contains = re.compile(rb"(?im)^[ \t]*CONTAINS[ \t]*(\r?\n)")
    if len(end.findall(source)) != 1 or len(branch.findall(source)) != 1 or len(contains.findall(source)) != 1:
        raise ValueError(f"{path.name}: expected exact EOF-label and CONTAINS pattern; refusing to alter copy")
    if contains.search(source).end() >= end.search(source).start():
        raise ValueError(f"{path.name}: expected labeled END PROGRAM after CONTAINS")
    source = end.sub(rb"\1", source)
    fixed = contains.sub(lambda match: number + b"\tCONTINUE" + match[1] + match[0], source)
    path.write_bytes(fixed)
    return True


NR_ABORT = re.compile(
    rb"(?im)^[ \t]*(?:nrerror:[ \t]*[^\r\n]*|(?:stop[ \t]+)?program terminated by "
    rb"(?:nrerror|assert[1-4]|assert_v|assert_eq[234n])[ \t]*\r?$)"
)


def abort_markers(*streams):
    """Recognize these helpers even when their character STOP exits zero."""
    unique = dict.fromkeys(
        match.group().strip().decode("utf-8", "replace")
        for stream in streams for match in NR_ABORT.finditer(stream)
    )
    return list(unique)[:8]


def run(argv, cwd, timeout, stdin=None, record_runtime=False):
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        try:
            p = subprocess.run(argv, cwd=cwd, timeout=timeout, input=stdin if stdin else None,
                               stdin=subprocess.DEVNULL if not stdin else None, stdout=out, stderr=err)
        except subprocess.TimeoutExpired:
            return {"exit": 124, "diagnostic": f"timeout after {timeout} seconds"}
        if out.tell() > MAX_LOG or err.tell() > MAX_LOG:
            return {"exit": 125, "diagnostic": "exceeded 2 MiB stdout or stderr budget"}
        out.seek(0)
        err.seek(0)
        output = out.read()
        errors = err.read()
        diagnostic = (errors or (output if p.returncode else b"")).decode("utf-8", "replace").splitlines()
        row = {"exit": p.returncode, "diagnostic": "\n".join(diagnostic[:14])}
        if record_runtime:
            # Preserve numeric text rather than claiming a numerical comparison.
            normalized = b" ".join(output.split())
            markers = abort_markers(output, errors)
            row.update(nr_abort_markers=markers, smoke_completed=(p.returncode == 0 and not markers))
            row.update(stdout_bytes=len(output), stdout_sha256=hashlib.sha256(output).hexdigest(),
                       normalized_stdout_sha256=hashlib.sha256(normalized).hexdigest())
        return row


def source_info(sources):
    bodies = {n: p.read_text(encoding="latin-1") for n, p in sources.items()}
    providers = {}
    for n, body in bodies.items():
        for match in MODULE.findall(body):
            name = match.lower()
            if name in providers:
                raise ValueError(f"duplicate module source for {name}")
            providers[name] = n
    dependencies = {
        n: {providers[m] for match in USE.findall(body)
            if (m := match.lower()) in providers and providers[m] != n}
        for n, body in bodies.items()
    }
    return bodies, dependencies


def ordered_layers(names, dependencies):
    pending = set(names)
    while pending:
        ready = sorted(n for n in pending if not dependencies[n] & pending)
        if not ready:
            raise ValueError("cycle in source module dependencies")
        yield ready
        pending.difference_update(ready)


def census(archive, gnu, ar, candidate, input_dir, smoke_inputs, fix_eof_labels, prioritize_recipes, workers, build_timeout, run_timeout):
    with tempfile.TemporaryDirectory(prefix="nr90-ref-") as tmp:
        root = Path(tmp)
        extract(archive, root)
        recipes = {p.name: p for p in (root / "f90/recipes").glob("*.f90")}
        examples = {p.name: p for p in (root / "f90/examples").glob("*.f90")}
        corrected = {n for n, p in examples.items() if fix_eof_labels and relocate_eof_label(p)}
        data = {p.name.upper(): p for p in (root / "f90/data").glob("*.DAT")}
        if not examples or not all(n in recipes for n in COMMON):
            raise ValueError("missing Numerical Recipes examples or shared modules")
        sources = recipes | examples
        bodies, dependencies = source_info(sources)
        objects = root / "obj"
        objects.mkdir()
        exe = "example.exe"

        def compile_recipe(n):
            obj = Path(n).with_suffix(".o").name
            return n, run([gnu, *FLAGS, "-c", recipes[n], "-o", obj], objects, build_timeout)

        def example(n):
            work = root / "runs" / Path(n).stem
            work.mkdir(parents=True)
            for p in data.values():
                shutil.copyfile(p, work / p.name)
            fixture = SMOKE.get(Path(n).stem) if smoke_inputs else None
            stdin = fixture.encode("ascii") if fixture is not None else None
            input_source = "smoke" if stdin is not None else "EOF"
            if input_dir:
                p = input_dir / Path(n).with_suffix(".in")
                if p.is_file():
                    if p.stat().st_size > SOURCE_LIMIT:
                        raise ValueError(f"fixture for {n} is too large")
                    stdin = p.read_bytes()
                    input_source = "file"
            # This driver provides its own DERIVS and needs the chapter's
            # SPHFPT and SHOOTF objects without the shadowing archive members.
            extra = []
            if n == "xsphfpt.f90":
                extra = [objects / "sphfpt.o", objects / "shootf.o"]
            build = run([gnu, *FLAGS, "-I", objects, examples[n], *extra, objects / "recipes.a",
                         "-Wl,-Map,link.map", "-o", exe], work, build_timeout)
            row = {"gnu_build": build, "input": input_source, "temporary_eof_label_correction": n in corrected}
            if build["exit"]:
                return n, row
            members = set(LIBRARY_MEMBER.findall((work / "link.map").read_text(errors="replace")))
            picked = {m + ".f90" for m in members} | {p.with_suffix(".f90").name for p in extra}
            if picked - recipes.keys():
                raise ValueError(f"link map for {n} named an unknown recipe")
            # GNU uses .mod files independently of whether their modules
            # contribute linked storage; close those edges separately.
            picked |= dependencies[n] | set(COMMON)
            original = set()
            while picked != original:
                original = picked.copy()
                for recipe in original:
                    picked |= dependencies[recipe]
            if n in picked:
                # The driver source publishes the module but also contains the
                # main; ffort's ordered-source loader may reject a file after it.
                # Keep such recipes after the driver and record the order.
                ordered = [i for layer in ordered_layers(picked, dependencies) for i in layer]
            else:
                ordered = [i for layer in ordered_layers(picked | {n}, dependencies) for i in layer if i != n] + [n]
            if not prioritize_recipes:
                for i, name in enumerate(COMMON):
                    if not dependencies[name] <= set(COMMON[:i]):
                        raise ValueError(f"{name}: shared-prefix module order does not satisfy USE dependencies")
                ordered = list(COMMON) + [i for i in ordered if i not in COMMON]
            row["source_order"] = ordered
            row["gnu_run"] = run([work / exe], work, run_timeout, stdin, record_runtime=True)

            if candidate:
                ff = [candidate, *(sources[i] for i in ordered)]
                check = run([ff[0], "--check", *ff[1:]], work, build_timeout)
                row["ffort_check"] = check
                if not check["exit"]:
                    # Read only literal DATA resource paths found in the exact
                    # source bundle, with writes still disabled.
                    keys = sorted({m for i in ordered for m in RESOURCE.findall(bodies[i]) if m.upper() in data})
                    options = [arg for k in keys for arg in ("--resource", f"{k}={data[k.upper()]}")]
                    actual = run([ff[0], *options, *ff[1:]], work, run_timeout, stdin, record_runtime=True)
                    row["ffort_run"] = actual
                    row["normalized_stdout_exact"] = (
                        actual.get("smoke_completed", False) and row["gnu_run"].get("smoke_completed", False)
                        and actual["normalized_stdout_sha256"] == row["gnu_run"]["normalized_stdout_sha256"]
                    )
            return n, row

        results = {}
        with ThreadPoolExecutor(max_workers=workers) as pool:
            # A recipe (ASOLVE/ATIMES in v2.10a) may import a module
            # declared alongside an example main rather than in recipes/.
            seed_drivers = sorted(set().union(*(dependencies[n] for n in recipes)) & examples.keys())
            deferred = {n for n in recipes if dependencies[n] & set(seed_drivers)}
            for layer in ordered_layers(recipes.keys() - deferred, dependencies):
                results.update(pool.map(compile_recipe, layer))
            for n in seed_drivers:
                if not dependencies[n] <= results.keys() or any(results[d]["exit"] for d in dependencies[n]):
                    raise ValueError(f"cannot build module seed prerequisites for {n}")
                seed = run([gnu, *FLAGS, "-c", examples[n], "-o", "module_seed.o"], objects, build_timeout)
                if seed["exit"]:
                    raise ValueError(f"cannot compile module seed {n}: {seed['diagnostic']}")
            for layer in ordered_layers(deferred, dependencies):
                results.update(pool.map(compile_recipe, layer))
            packed = [Path(n).with_suffix(".o").name for n, result in sorted(results.items()) if not result["exit"]]
            archive_result = run([ar, "rcs", "recipes.a", *packed], objects, build_timeout)
            if archive_result["exit"]:
                raise ValueError(archive_result["diagnostic"])

            return {"gnu_recipes": results, "examples": dict(pool.map(example, sorted(examples)))}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--ar", default="ar")
    parser.add_argument("--candidate", type=Path)
    parser.add_argument("--prioritize-recipes", action="store_true",
                        help="expose independent early errors by using dependency order without forcing the shared modules first")
    parser.add_argument("--fix-eof-labels", action="store_true",
                        help="test five optional driver label relocations in temporary copies only")
    parser.add_argument("--smoke-inputs", action="store_true", help="run built-in original smoke inputs")
    parser.add_argument("--inputs", type=Path, help="optional directory of per-driver .in files")
    parser.add_argument("--json", type=Path, required=True)
    parser.add_argument("--workers", type=int, choices=range(1, 9), default=2)
    parser.add_argument("--build-timeout", type=int, default=40)
    parser.add_argument("--run-timeout", type=int, default=5)
    args = parser.parse_args()
    if min(args.build_timeout, args.run_timeout) < 1:
        parser.error("timeouts must be positive")
    gnu, ar = shutil.which(args.gnu), shutil.which(args.ar)
    if not gnu or not ar:
        parser.error("gfortran and ar must resolve to executable paths")
    try:
        result = census(args.archive.resolve(), gnu, ar,
                        args.candidate.resolve() if args.candidate else None,
                        args.inputs.resolve() if args.inputs else None, args.smoke_inputs, args.fix_eof_labels,
                        args.prioritize_recipes, args.workers,
                        args.build_timeout, args.run_timeout)
    except (ValueError, OSError) as exc:
        parser.exit(2, f"{exc}\n")
    args.json.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"GNU compiled recipes: {sum(row['exit'] == 0 for row in result['gnu_recipes'].values())}"
          f"/{len(result['gnu_recipes'])}")
    rows = result["examples"]
    for stage in ("gnu_build", "gnu_run", "ffort_check", "ffort_run"):
        counts = Counter(row[stage]["exit"] for row in rows.values() if stage in row)
        if stage != "gnu_build" and not counts:
            continue
        print(f"{stage}: {counts.get(0, 0)} exit zero / {sum(counts.values())} attempted"
              f" ({len(rows)} driver files)")
        if stage.endswith("_run"):
            runs = [row[stage] for row in rows.values() if stage in row]
            stopped = sum(bool(row.get("nr_abort_markers")) and row["exit"] == 0 for row in runs)
            completed = sum(row.get("smoke_completed", False) for row in runs)
            print(f"  {completed} smoke runs completed with no NR abort marker"
                  f" ({stopped} NR aborts exited zero)")
    if args.candidate:
        print(f"Runs with exact whitespace-normalized stdout: "
              f"{sum(bool(row.get('normalized_stdout_exact')) for row in rows.values())}")


if __name__ == "__main__":
    main()
