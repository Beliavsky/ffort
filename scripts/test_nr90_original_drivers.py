"""Compare unchanged Numerical Recipes example drivers with GNU Fortran."""
import argparse
from decimal import Decimal
from math import isclose, sqrt
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from nr90_reference import SMOKE, abort_markers, extract
from test_nr90_real_fft import corrected_caller_interface


def machar_values(output):
    names = "ibeta it irnd ngrd machep negep iexp minexp maxexp eps epsneg xmin xmax".split()
    pairs = []
    for line in output.decode("ascii").splitlines():
        m = re.fullmatch(r"\s*([a-z]+)\s*=\s*([+-]?(?:\d+[.]?\d*|[.]\d+)(?:[ED][+-]?\d+)?)\s*", line, re.I)
        if not m:
            raise ValueError(f"unexpected MACHAR output line: {line!r}")
        pairs.append((m[1], Decimal(m[2].upper().replace("D", "E"))))
    if [name for name, _ in pairs] != names:
        raise ValueError(f"MACHAR output labels differ: {pairs!r}")
    return pairs


def cisi_close(reference, candidate):
    # F6.2 and four F12.6 columns. Preserve all headers, coordinates, and
    # reference data exactly. Only the two computed columns may differ
    # by one unit in the last displayed decimal.
    g, f = reference.decode("ascii").splitlines(), candidate.decode("ascii").splitlines()
    if len(g) != len(f) or len(g) < 3 or g[:2] != f[:2]:
        return False
    for left, right in zip(g[2:], f[2:]):
        if left == right:
            continue
        if len(left) != 54 or len(right) != 54:
            return False
        for lo, hi, calculated in ((0, 6, False), (6, 18, False), (18, 30, True),
                                   (30, 42, False), (42, 54, True)):
            a, b = left[lo:hi], right[lo:hi]
            if a != b and (not calculated or abs(Decimal(a.strip()) - Decimal(b.strip())) > Decimal("0.000001")):
                return False
    return True


def cholsl_close(reference, candidate):
    # Preserve the input and reconstructed matrices. Compare the final
    # single-precision product with the exact RHS printed by each driver.
    title = b"Check solution vector:"
    gh, gm, gt = reference.partition(title)
    fh, fm, ft = candidate.partition(title)
    if not gm or not fm or gh.split() != fh.split():
        return False
    g, f = [Decimal(x.decode("ascii")) for x in gt.split()], [Decimal(x.decode("ascii")) for x in ft.split()]
    return (len(g) == len(f) == 6 and g[1::2] == f[1::2]
            and all(abs(pair[i] - pair[i + 1]) <= Decimal("0.00001")
                    for pair in (g, f) for i in range(0, 6, 2)))


def numeric_output_close(reference, candidate, tol):
    # Layout and every nonnumeric token must match exactly. Apply the stated
    # tolerance only to already corresponding, numeric-only output lines.
    g, f = reference.decode("ascii").splitlines(), candidate.decode("ascii").splitlines()
    if len(g) != len(f):
        return False
    for x, y in zip(g, f):
        if x == y:
            continue
        a, b = x.split(), y.split()
        if not a or len(a) != len(b):
            return False
        def numeric(fields):
            return all(re.fullmatch(r"[+-]?(?:[0-9]+[.][0-9]*|[.][0-9]+)(?:[eE][+-]?[0-9]+)?", v)
                       for v in fields)
        if not numeric(a) or not numeric(b):
            return False
        if any(abs(Decimal(u)-Decimal(v))>tol for u,v in zip(a,b)):
            return False
    return True



def svbksb_close(reference, candidate):
    """Compare all printed solutions and independently bound both residuals."""
    left, right = reference.decode("ascii").splitlines(), candidate.decode("ascii").splitlines()
    if len(left) != len(right):
        return False
    rhs = None
    solutions = products = 0
    for i, (g, f) in enumerate(zip(left, right)):
        preceding = left[i-1].strip() if i else ""
        if preceding not in ("Solution vector is:", "Original right-hand side vector:",
                             "Result of (matrix)*(sol'n vector):"):
            if g != f:
                return False
            continue
        gx, fx = [Decimal(v) for v in g.split()], [Decimal(v) for v in f.split()]
        if not gx or len(gx) != len(fx):
            return False
        if preceding == "Solution vector is:":
            solutions += 1
            if any(abs(u-v)>Decimal("0.00002") for u,v in zip(gx,fx)):
                return False
        elif preceding == "Original right-hand side vector:":
            if gx != fx:
                return False
            rhs = gx
        else:
            products += 1
            if rhs is None or len(rhs)!=len(gx):
                return False
            if any(abs(u-b)>Decimal("0.00005") for xs in (gx,fx) for u,b in zip(xs,rhs)):
                return False
            rhs = None
    return solutions == products == 8 and rhs is None


def svdcmp_close(reference, candidate):
    """Validate thin-SVD results without requiring the same signs or null basis."""
    labels = ("Decomposition Matrices:", "Matrix U", "Diagonal of Matrix W",
              "Matrix V-Transpose", "Check product against original matrix:",
              "Original Matrix:", "Product U*W*(V-Transpose):",
              "***********************************", "Press RETURN for next problem")

    def parse(stdout):
        cases = []
        label_index = -1
        groups = {}
        for line in stdout.decode("ascii").splitlines():
            line = line.strip()
            if line in labels:
                if line != labels[(label_index+1) % len(labels)]:
                    raise ValueError("unexpected SVD driver output section")
                label_index = (label_index+1) % len(labels)
                if label_index == 0:
                    groups = {i: [] for i in (1,2,3,5,6)}
                elif label_index == len(labels)-1:
                    cases.append(groups)
            else:
                if label_index not in groups:
                    raise ValueError("unexpected SVD driver output")
                row = [Decimal(v) for v in line.split()]
                if not row or not all(v.is_finite() for v in row):
                    raise ValueError("non-finite or empty SVD row")
                groups[label_index].append(row)
        return cases if label_index == len(labels)-1 else []

    def consistent(groups):
        u, w_rows, vt, orig, product = (groups[i] for i in (1,2,3,5,6))
        if len(w_rows) != 1:
            return False
        w = w_rows[0]
        m, n = len(orig), len(w)
        if not 0 < n <= m or len(u) != m or len(product) != m or len(vt) != n:
            return False
        if any(len(row) != n for rows in (u,vt,orig,product) for row in rows):
            return False
        if any(x < 0 for x in w):
            return False
        for j in range(n):
            for k in range(n):
                if abs(sum(row[j]*row[k] for row in u) - int(j == k)) > Decimal("0.00002"):
                    return False
                if abs(sum(a*b for a,b in zip(vt[j],vt[k])) - int(j == k)) > Decimal("0.00002"):
                    return False
        for i in range(m):
            for j in range(n):
                if abs(orig[i][j]-product[i][j]) > Decimal("0.0001"):
                    return False
                approx = sum(u[i][k]*w[k]*vt[k][j] for k in range(n))
                if abs(approx-orig[i][j]) > Decimal("0.0001"):
                    return False
        return True

    left, right = parse(reference), parse(candidate)
    return len(left) == len(right) == 3 and all(
        consistent(g) and consistent(f) and g[5] == f[5]
        and len(g[2][0]) == len(f[2][0])
        and all(abs(u-v) <= Decimal("0.00005") for u,v in zip(sorted(g[2][0]),sorted(f[2][0])))
        for g,f in zip(left,right)
    )

def polcoe_close(reference, candidate):
    """Exact layout and sample values; single-precision coefficient errors are bounded."""
    left, right = reference.decode("ascii").splitlines(), candidate.decode("ascii").splitlines()
    if len(left) != len(right) or len(left) != 32:
        return False
    samples = coefficients = 0
    for gl, fl in zip(left, right):
        g, f = gl.split(), fl.split()
        numeric = lambda fields: all(re.fullmatch(r"[+-]?[0-9]+[.][0-9]+", v) for v in fields)
        if not g or not numeric(g):
            if gl != fl:
                return False
            continue
        if len(f) != len(g) or not numeric(f):
            return False
        gv, fv = [Decimal(v) for v in g], [Decimal(v) for v in f]
        if len(gv) == 5:
            coefficients += 1
            if any(abs(u-v) > Decimal("0.00006") for u,v in zip(gv,fv)):
                return False
        elif len(gv) == 3:
            samples += 1
            if g[:2] != f[:2] or abs(gv[2]-fv[2]) > Decimal("0.00006"):
                return False
            if any(abs(row[1]-row[2]) > Decimal("0.0015") for row in (gv,fv)):
                return False
        else:
            return False
    return samples == 20 and coefficients == 2


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", default="gfortran")
    p.add_argument("--only", nargs="+", help="Run only these unchanged driver names, with or without an x prefix")
    p.add_argument("--include-sor", action="store_true", help="Also run XSOR with a 10-million-step ffort budget")
    p.add_argument("--repair-caller-interfaces", action="store_true",
                   help="include CORREL/CONVLV with temporary corrections to their stale interface INTENTs")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-original-drivers-") as temp:
        wd = Path(temp)
        extract(a.archive.resolve(), wd)
        recipes, examples = wd / "f90/recipes", wd / "f90/examples"
        common = tuple(recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr"))
        for filename in ("DATES.DAT", "FNCVAL.DAT", "MATRX1.DAT", "MATRX3.DAT", "SPCTRL.DAT", "TABLE.DAT"):
            shutil.copyfile(wd / "f90/data" / filename, wd / filename)
        resources = {"caldat": "DATES.DAT", "julday": "DATES.DAT",
                     **dict.fromkeys(("sncndn", "cisi", "frenel"), "FNCVAL.DAT"),
                     **dict.fromkeys(("lubksb", "qrdcmp", "svbksb"), "MATRX1.DAT"), "memcof": "SPCTRL.DAT",
                     "svdcmp": "MATRX3.DAT", **dict.fromkeys(("cntab1", "cntab2"), "TABLE.DAT")}
        cases = {
            "probks": ("probks",),
            "machar": ("machar",),
            "caldat": ("caldat", "julday"),
            "cntab1": ("cntab1", "gammln", "gammq", "gcf", "gser"),
            "cntab2": ("cntab2",),
            "pearsn": ("betacf", "betai", "gammln", "pearsn"),
            "vander": ("vander",),
            "ddpoly": ("ddpoly", "factrl", "gammln"),
            "flmoon": ("caldat", "flmoon", "julday"),
            "julday": ("julday",),
            "sncndn": ("sncndn",),
            "cisi": ("cisi",),
            "frenel": ("frenel",),
            "hunt": ("hunt",),
            "moment": ("moment",),
            "polint": ("polint",),
            "poldiv": ("poldiv",),
            "polcoe": ("polcoe",),
            "pzextr": ("pzextr",),
            "rzextr": ("rzextr",),
            "pccheb": ("chebpc", "pccheb", "pcshft"),
            "toeplz": ("toeplz",),
            "ratint": ("ratint",),
            "gauleg": ("gauleg",),
            "balanc": ("balanc",),
            "banmul": ("banmul",),
            "cholsl": ("choldc", "cholsl"),
            "elmhes": ("balanc", "elmhes"),
            "eigsrt": ("eigsrt", "jacobi"),
            "fgauss": ("fgauss",),
            "four1": ("four1", "fourrow"),
            "twofft": ("four1", "fourrow", "twofft"),
            "realft": ("four1", "fourrow", "realft"),
            "cosft1": ("four1", "fourrow", "realft", "cosft1"),
            "cosft2": ("four1", "fourrow", "realft", "cosft2"),
            "sinft": ("four1", "fourrow", "realft", "sinft"),
            "svdvar": ("svdvar",),
            "svbksb": ("pythag", "svbksb", "svdcmp"),
            "svdcmp": ("pythag", "svdcmp"),
            "lubksb": ("lubksb", "ludcmp"),
            "memcof": ("memcof",),
            "qrdcmp": ("qrdcmp",),
            "igray": ("igray",),
        }
        corrected_cases = ("correl", "convlv")
        corrected_interface = None
        if a.repair_caller_interfaces:
            corrected_interface = corrected_caller_interface(common[2], wd/"nr_repaired_intents.f90")
            for name in corrected_cases:
                cases[name] = ("four1", "fourrow", "realft", name)
        if a.include_sor:
            cases["sor"] = ("sor",)
        if a.only:
            requested = [name.lower().removeprefix("x") for name in a.only]
            if any(name not in cases for name in requested):
                p.error("unknown or disabled example; use --include-sor for xsor or --repair-caller-interfaces for xcorrel and xconvlv")
            cases = {name: cases[name] for name in requested}

        def run(*argv, input_data=b""):
            return subprocess.run(argv, cwd=wd, input=input_data, capture_output=True, timeout=45)

        for routine, dependencies in cases.items():
            proto_corrected = routine in corrected_cases
            case_common = (*common[:2], corrected_interface) if proto_corrected else common
            original = (*case_common, *(recipes / (name + ".f90") for name in dependencies),
                        examples / ("x" + routine + ".f90"))
            exe = wd / ("reference-" + routine + ".exe")
            resource = resources.get(routine)
            options = ("--resource", f"{resource}={wd / resource}") if resource else ()
            if routine == "sor":
                options += ("--max-steps", "10000000")
            input_data = SMOKE.get("x" + routine, "").encode("ascii")
            if routine == "igray":
                # Exercise Gray-code conversions and the nested DO, then EOF;
                # the full unchanged smoke census also tests immediate EOF.
                input_data = b"0 20\n31 35\n"

            built = run(a.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *original, "-o", exe)
            if built.returncode:
                p.exit(1, built.stderr.decode("utf-8", errors="replace"))
            g = run(exe, input_data=input_data)
            f = run(a.candidate.resolve(), *options, *original, input_data=input_data)
            if (g.returncode or f.returncode or not g.stdout or not f.stdout
                    or abort_markers(g.stdout, g.stderr, f.stdout, f.stderr)):
                p.exit(1, f"x{routine} did not complete: GNU={g!r}, ffort={f!r}\n")
            if routine == "machar":
                equal = machar_values(g.stdout) == machar_values(f.stdout)
                verification = "all 13 numeric values match exactly"
            elif routine == "cisi":
                equal = cisi_close(g.stdout, f.stdout)
                verification = "computed columns agree within one unit in the last displayed decimal"
            elif routine == "cholsl":
                equal = cholsl_close(g.stdout, f.stdout)
                verification = "matched reconstructed matrix, residual within 1e-5 of exact RHS"
            elif routine in ("cntab1", "cntab2", "ddpoly", "eigsrt", "four1", "pearsn", "pzextr", "rzextr", "twofft", "vander",
                             "realft", "cosft1", "cosft2", "sinft", "correl", "convlv"):
                equal = g.stdout == f.stdout
                verification = "all stdout bytes match"
            elif routine == "polcoe":
                equal = polcoe_close(g.stdout, f.stdout)
                verification = "coefficients and evaluation within 6e-5; exact labels, coordinates and reference values"
            elif routine == "svdcmp":
                equal = svdcmp_close(g.stdout, f.stdout)
                verification = "singular values agree within 5e-5 and independent reconstruction within 1e-4"
            elif routine == "svbksb":
                equal = svbksb_close(g.stdout, f.stdout)
                verification = "solutions within 2e-5 of GNU and reconstructed right-hand sides within 5e-5"
            elif routine in ("lubksb", "qrdcmp"):
                equal = numeric_output_close(g.stdout, f.stdout, Decimal("0.000005"))
                verification = "numeric output agrees within 5e-6, with unchanged labels and layout"
            elif routine in ("balanc", "elmhes", "fgauss", "igray"):
                equal = g.stdout.split() == f.stdout.split()
                verification = "all output tokens match exactly"
                if routine == "igray":
                    assert b"NORMAL COMPLETION" in f.stdout and b"WRONG" not in f.stdout
                    assert len(f.stdout.splitlines()) > 15
            else:
                equal = g.stdout.splitlines() == f.stdout.splitlines()
                verification = "all stdout lines match exactly"
            if not equal:
                p.exit(1, f"x{routine} output differs: GNU={g.stdout!r}, ffort={f.stdout!r}\n")
            label = "temporary interface correction" if proto_corrected else "unchanged"
            print(f"PASS {label} x{routine}: {verification}")

        if a.only:
            return
        invalid = wd / "invalid_calendar.f90"
        invalid.write_text(
            "program invalid_calendar\n    use nr, only : julday\n    implicit none\n"
            "    integer :: date\n    date = julday(1, 1, 0)\n"
            "    print *, 'continued unexpectedly', date\nend program\n",
            encoding="ascii",
        )
        bundle = (*common, recipes / "julday.f90", invalid)
        exe = wd / "reference-invalid-calendar.exe"
        built = run(a.gnu, "-std=legacy", "-fcheck=all", *bundle, "-o", exe)
        if built.returncode:
            p.exit(1, built.stderr.decode(errors="replace"))
        for tool, result in (("GNU", run(exe)), ("ffort", run(a.candidate.resolve(), *bundle))):
            if (result.returncode != 0 or b"there is no year zero" not in result.stdout
                    or b"STOP program terminated by nrerror" not in result.stderr
                    or b"continued unexpectedly" in result.stdout):
                p.exit(1, f"{tool} did not preserve original JULDAY's error path: {result!r}\n")
        print("PASS original JULDAY rejects year zero through NRUTIL's character STOP")

        interval = wd / "shifted_quadrature.f90"
        interval.write_text(
            "program shifted_quadrature\n"
            "    use nr, only: gauleg\n    implicit none\n"
            "    integer :: k\n    real :: nodes(6), weights(7)\n"
            "    nodes=-111.0; weights=222.0\n"
            "    call gauleg(-2.0,4.0,nodes(2:4),weights(3:5))\n"
            "    print '(6f18.9)', nodes\n    print '(7f18.9)', weights\n"
            "    do k=0,5\n"
            "        print '(f18.9)', sum(weights(3:5)*(nodes(2:4)-1.0)**k)\n"
            "    end do\nend program\n",
            encoding="ascii",
        )
        bundle = (*common, recipes / "gauleg.f90", interval)
        exe = wd / "reference-shifted-quadrature.exe"
        built = run(a.gnu, "-std=legacy", "-fcheck=all", *bundle, "-o", exe)
        if built.returncode:
            p.exit(1, built.stderr.decode(errors="replace"))
        offset = 3 * sqrt(3 / 5)
        expected = [-111.0, 1 - offset, 1.0, 1 + offset, -111.0, -111.0,
                    222.0, 222.0, 5 / 3, 8 / 3, 5 / 3, 222.0, 222.0,
                    6.0, 0.0, 18.0, 0.0, 486 / 5, 0.0]
        for tool, result in (("GNU", run(exe)), ("ffort", run(a.candidate.resolve(), *bundle))):
            if result.returncode or abort_markers(result.stdout, result.stderr):
                p.exit(1, f"{tool} shifted quadrature failed: {result!r}\n")
            values = [float(field) for field in result.stdout.split()]
            if len(values) != len(expected) or not all(
                isclose(x, y, rel_tol=2e-6, abs_tol=2e-5) for x, y in zip(values, expected)
            ):
                p.exit(1, f"{tool} shifted quadrature differs from its analytic values: {values!r}\n")
        print("PASS original GAULEG on [-2,4]: three nodes and weights, centered moments through degree five; untouched sentinels")


if __name__ == "__main__":
    main()
