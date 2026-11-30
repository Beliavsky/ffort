"""Check unchanged RAN_STATE/RAN1 growth and seed replay from a local NR90 ZIP."""

import argparse
from pathlib import Path
import struct
import subprocess
import tempfile
try:
    import resource
except ImportError:
    resource = None

from nr90_reference import extract


PROBE = """
program replay
    use nrtype, only: sp
    use nr, only: ran1
    use ran_state, only: ran_seed, ran_init, ranv, rans
    implicit none
    integer :: size_now, pre(15), after(25), replayed(25), after_small(25), vector_raw(4), raw_scalar
    integer :: after_matrix(5,5), small_matrix(5,5)
    real(sp) :: s, small(2), big(4), repeat_big(4), s_reference
    call ran_seed(sequence=37)
    call ran1(s)
    call ran_seed(size=size_now)
    if(size_now/=5.or.size(ranv)/=0)error stop 1
    call ran1(small)
    call ran_seed(size=size_now)
    if(size_now/=15)error stop 2
    call ran_seed(get=pre)
    call ran1(big)
    vector_raw=ranv(:4)
    call ran1(s)
    raw_scalar=rans
    s_reference=s
    call ran_seed(size=size_now)
    if(size_now/=25)error stop 3
    call ran_seed(get=after)
    call ran_seed(sequence=37)
    call ran_init(3)
    call ran_seed(put=pre)
    call ran1(repeat_big)
    if(any(repeat_big/=big).or.any(ranv(:4)/=vector_raw))error stop 4
    call ran1(s)
    if(s/=s_reference.or.rans/=raw_scalar)error stop 5
    call ran_seed(get=replayed)
    if(any(replayed/=after))error stop 6
    call ran1(small)
    call ran_seed(get=after_small)
    after_matrix=reshape(after,[5,5])
    small_matrix=reshape(after_small,[5,5])
    if(any(small_matrix(4:5,:)/=after_matrix(4:5,:)))error stop 7
    print '(5i15)',vector_raw,raw_scalar
    print '(25i15)',pre
    print '(25i15)',after
    print '(25i15)',after_small
end program
"""


# Independent integer witnesses. These also distinguish a repeatable but
# incorrect replay from the archived algorithm, before any float formatting.
WITNESS = """
program witness
    use nrtype, only: sp
    use nr, only: ran1
    use ran_state, only: ran_seed, ran_init, ranv, rans
    implicit none
    integer :: state(15)
    real(sp) :: scalar, pair(2), four(4)
    call ran_seed(sequence=17)
    call ran_init(3)
    call ran_seed(get=state)
    print '(15i15)', state
    call ran_seed(sequence=17)
    call ran1(scalar)
    print '(i15)',rans
    call ran1(pair)
    print '(2i15)',ranv
    call ran1(four)
    print '(4i15)',ranv
    call ran1(scalar)
    print '(i15)',rans
end program
"""

WITNESS_OUTPUT = [
    [1365211927, 32485711, 741794542, 2101916393, 1743903112,
     1748217288, 1054477124, 111809138, 249480547, -420307575,
     -914828133, 965800694, 1743710498, 1609877334, 634698766],
    [28022036],
    [-556814326, -841188174],
    [128020585, 247182287, -783173725, 276462846],
    [2016875526],
]


# GNU-only bit-precise control until FortFront supports scalar/array TRANSFER
# and hexadecimal formatted I/O. The candidate's integer witness is unchanged.
FLOAT_WITNESS = (WITNESS.replace(
    "program witness\n", "program witness\n    use iso_fortran_env, only: int32\n", 1)
    .replace("only: ran_seed, ran_init, ranv, rans", "only: ran_seed, ran_init, ranv, rans, amm")
    .replace("    print '(15i15)', state", "    print '(z8.8)', transfer(amm, 0_int32)")
    .replace("    print '(i15)',rans", "    print '(z8.8)', transfer(scalar, 0_int32)")
    .replace("    print '(2i15)',ranv", "    print '(2z8.8)', transfer(pair, [0_int32], 2)")
    .replace("    print '(4i15)',ranv", "    print '(4z8.8)', transfer(four, [0_int32], 4)"))
FLOAT_WITNESS_OUTPUT = [
    "AFFFFFFF",
    "3C55CA89",
    "3E84C13F3EC88E0C",
    "3D742E0C3DEBBB3C3EBAB9203E03D3E7",
    "3F706E27",
]


# A shared decimal probe avoids TRANSFER on the candidate. Ten emitted
# significant digits more than suffice to reconstruct each binary32 value.
FLOAT_DECIMAL = (WITNESS
    .replace("only: ran_seed, ran_init, ranv, rans", "only: ran_seed, ran_init, ranv, rans, amm")
    .replace("    print '(15i15)', state", "    print '(e18.10)', amm")
    .replace("    print '(i15)',rans", "    print '(e18.10)', scalar")
    .replace("    print '(2i15)',ranv", "    print '(2e18.10)', pair")
    .replace("    print '(4i15)',ranv", "    print '(4e18.10)', four"))


def binary32_lines(output):
    return ["".join(struct.pack(">f", float(part)).hex().upper() for part in line.split())
            for line in output.splitlines()]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", type=Path, help="also run FortFront")
    cli.add_argument("--candidate-wrap-int32", action="store_true",
                     help="run the candidate in its opt-in INTEGER(4) runtime compatibility mode")
    cli.add_argument("--gnu", default="gfortran")
    args = cli.parse_args()
    if args.candidate_wrap_int32 and not args.candidate:
        cli.error("--candidate-wrap-int32 requires --candidate")
    candidate_flags = ["--wrap-int32"] if args.candidate_wrap_int32 else []
    with tempfile.TemporaryDirectory(prefix="nr90-ran-state-") as tmp:
        wd = Path(tmp)
        extract(args.archive.resolve(), wd)
        recipes = wd/"f90/recipes"
        probe, exe = wd/"check_replay.f90", wd/"ref.exe"
        probe.write_text(PROBE, encoding="ascii")
        sources = [recipes/(name+".f90") for name in ("nrtype", "nrutil", "nr", "ran_state", "ran1")] + [probe]

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=60)

        # The unmodified library explicitly tests and relies on wraparound.
        built = run(args.gnu, "-O0", "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g = run(exe)
        assert g.returncode == 0, g
        packets = [[int(v) for v in line.split()] for line in g.stdout.splitlines()]
        assert list(map(len, packets)) == [5, 15, 25, 25], packets
        assert packets[0] == [-1921479131, -1703347700, 264187699, -696319628, -1353592565], packets
        if args.candidate:
            candidate = run(args.candidate.resolve(), *candidate_flags, *sources)
            assert candidate.returncode == 0 and candidate.stdout == g.stdout, (g, candidate)
        print("PASS unchanged RAN_STATE/RAN1: zero extent, seed replay, growth and untouched lanes"
              f" ({'GNU and FortFront' if args.candidate else 'GNU reference only'})")

        probe.write_text(WITNESS, encoding="ascii")
        built = run(args.gnu, "-O0", "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g = run(exe)
        assert g.returncode == 0, g
        actual = [[int(v) for v in line.split()] for line in g.stdout.splitlines()]
        assert actual == WITNESS_OUTPUT, actual
        if args.candidate:
            candidate = run(args.candidate.resolve(), *candidate_flags, *sources)
            assert candidate.returncode == 0, candidate
            actual = [[int(v) for v in line.split()] for line in candidate.stdout.splitlines()]
            assert actual == WITNESS_OUTPUT, actual
        trapped = wd/"ref_trap.exe"
        built = run(args.gnu, "-O0", "-g", "-fbacktrace", "-std=legacy", "-fcheck=all", "-ftrapv", *sources, "-o", trapped)
        assert built.returncode == 0, built
        # Avoid writing any core file from the deliberately trapped run.
        prior = resource.getrlimit(resource.RLIMIT_CORE) if resource else None
        if prior:
            resource.setrlimit(resource.RLIMIT_CORE, (0, prior[1]))
        try:
            check = run(trapped)
        finally:
            if prior:
                resource.setrlimit(resource.RLIMIT_CORE, prior)
        assert check.returncode != 0 and not check.stdout, check
        assert "ran_init" in check.stderr.lower() and ("sigabrt" in check.stderr.lower() or
                                                        "overflow" in check.stderr.lower()), check
        print("PASS fixed seed-17 integer witnesses and GNU checked-overflow control")
        probe.write_text(FLOAT_WITNESS, encoding="ascii")
        built = run(args.gnu, "-O0", "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g = run(exe)
        assert g.returncode == 0, g
        assert g.stdout.splitlines() == FLOAT_WITNESS_OUTPUT, g
        print("PASS seed-17 binary32 words with GNU (including integer-to-REAL rounding)")
        probe.write_text(FLOAT_DECIMAL, encoding="ascii")
        built = run(args.gnu, "-O0", "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g = run(exe)
        assert g.returncode == 0 and binary32_lines(g.stdout) == FLOAT_WITNESS_OUTPUT, g
        if args.candidate:
            candidate = run(args.candidate.resolve(), *candidate_flags, *sources)
            assert candidate.returncode == 0, candidate
            assert binary32_lines(candidate.stdout) == FLOAT_WITNESS_OUTPUT, candidate
            print("PASS FortFront binary32 words decoded from decimal output")



if __name__ == "__main__":
    main()
