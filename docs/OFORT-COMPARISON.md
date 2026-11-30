# ffort and ofort compared

This note compares ffort (this project, written in Fortran) with
[ofort](https://github.com/Beliavsky/ofort), a Fortran interpreter written in C by the
same author. It covers how each is built, how ffort does on ofort's test cases, whether
those tests should be imported, and whether the difference in coverage is an argument for
writing a Fortran interpreter in C.

Measured 2026-11-30 with ffort checkpoint v851 and ofort commit `38616aa`.

## The two projects

| | ofort | ffort |
|---|---|---|
| Language | C, about 53,000 lines | Fortran, about 152,000 lines (excluding vendored FortFront) |
| Approach | Pragmatic and broad: legacy features, file I/O, fixed form, extension modules, a native ABI, a `--fast` mode | Fail-closed subset: anything unsupported is rejected, and correctness is checked against gfortran |
| Expected test output | ofort's own compact output, compared byte for byte | gfortran's output |
| Licence | MIT | MIT |

ffort has about three times as much source code as ofort but supports less of the
language.

## How ffort does on ofort's tests

ofort's `tests/cases` folder has 715 tracked `.f90` programs, 431 of them with an
expected-output `.out` file. ffort v851 was run on those 431 with the default step limit.
Outputs were compared token by token, with whitespace ignored and numeric tokens compared
as numbers.

| Result | Cases |
|---|---|
| Same output | 94 |
| Same values, different number formatting (`5.00000000` against ofort's `5.0`) | 41 |
| Real output differences | 5 |
| Runtime error | 11 |
| Rejected as unsupported | 280 |

ffort agrees with ofort on 135 of the 431 cases (31%).

None of the differences is an ffort bug:

- **Three disagree with gfortran, not with ffort** (`xscan`, `xverify`,
  `xmodule_duplicate_elemental`). ffort matches gfortran in all three; ofort puts a space
  between adjacent character items in `print *` (`AB CD` against gfortran's `ABCD`).
- **Two print values that depend on the compiler.** `xnamed_args` prints the random-seed
  size and clock rate, and `xselected_kind` reflects that ffort only has integer kinds 4
  and 8.
- **The 11 runtime errors are mostly ffort's deliberate limits:**
  - the 1,000,000-step budget;
  - files that must be authorised with `--resource`;
  - standard input that isn't supplied;
  - checked arithmetic, such as `TAND(90)` and division by zero (the division-by-zero
    case doesn't even compile with gfortran).

The 280 rejections are a useful backlog for ffort. The biggest groups:

| Rejection | Cases |
|---|---|
| File starts with a UTF-8 byte-order mark | 69 |
| Derived type defined in the main program (`type :: t` gives "Expected (, found ::") | 24 |
| `PROCEDURE(interface)` callback arguments outside the supported form | 14 |
| ISO_FORTRAN_ENV names, derived-type components, attributes, external procedures | about 6 each |
| `abstract interface`, ASSOCIATE forms, USE ordering, pointers | about 4–5 each |

The byte-order mark is an easy fix, since gfortran accepts it. Stripping the marks rescued
only 5 of those 69 programs, though, because most of them are also newer-feature tests.

## Should ofort's tests be imported?

Yes, but not as they are.

1. **Regenerate expected output with gfortran.** Don't use ofort's `.out` files: they use
   ofort's formatting (shortest reals, no leading blank, spaces between character items),
   and three are wrong by gfortran's standard. This also covers the 284 tracked cases that
   have no `.out` file at all.
2. **Split by status:**
   - The roughly 135 that work become regression tests.
   - The rest go in a pending list labelled with the current rejection message, so a test
     flips to passing as features land.

   The existing `tests/complex` folder, with its `focused-manifest.json`, already holds
   ofort cases and can serve as the model.
3. **Leave out or mark separately:**
   - the 3 files named like Fujitsu compiler test-suite files (`0060_0015.f90`,
     `0114_0020.f90`, `0297_0051.f90`), which come from a separately licensed suite;
   - output that depends on the compiler (seed size, clock rate, kinds);
   - programs that use `random_number`, since ffort's random sequence is deliberately
     fixed and differs from gfortran's;
   - cases that need input files or standard input, unless the test passes `--resource`
     or `--input`;
   - the stray `.asv#` editor backup in ofort's tracked files.
4. **Fix the byte-order mark in ffort** rather than stripping it from the files.

## Is this an argument for writing the interpreter in C?

Not on its own. The difference in size and coverage comes mostly from how ffort was
designed and developed, not from the language it's written in. Fortran does have real
weaknesses for writing an interpreter, but they account for a smaller share of the gap.

### Why ffort is large but narrow

- **Features are added in very narrow pieces.** The v851 release note describes its whole
  change as: a scalar REAL function can now receive two procedure arguments, a rank-one
  REAL mapping function and a stage subroutine that accepts it, called from a direct
  assignment in the main program. That is one specific calling pattern, not "procedure
  arguments". The test names show the same thing: `weighted_callback_relay_binding`,
  `nested_child_vector_gather_guards`. Each such slice needs its own parsing, checking and
  execution code, so code grows with the number of patterns rather than with the number
  of language features.
- **Fail-closed design costs code.** Every supported form needs explicit checks that
  reject its unsupported neighbours, with tests for those rejections. That is the point of
  ffort's design, but it can easily double the code per feature. ofort accepts first and
  checks less.
- **Programs are checked twice.** ffort parses each program with its own parser and then
  cross-checks it against FortFront's analysis, so a lot of code exists purely to make the
  two agree.
- **Special cases instead of general mechanisms.** `src/fi_ir.f90` alone is 63,000 lines,
  about 40% more than all of ffort's source in version 0.49. An intermediate
  representation that large suggests each feature got its own representation rather than
  reusing common ones.

None of that comes from Fortran. An AI agent working the same way in C would produce a
similarly large C program.

### Where the language does matter

**Points against Fortran:**

- **No tagged unions or cheap variant types.** This is what slowed ffort's evaluator:
  every value is a record with allocatable fields, so values get allocated and copied all
  the time. In C a value is a small struct with a union and costs almost nothing.
- **No templates or standard containers yet.** There are no generic hash maps, vectors or
  trees in the standard library. Fortran 2023's templates aren't available in compilers,
  so each container gets written again for each type.
- **String handling is clumsy.** Variable-length strings and string building take more
  code.
- **Builds are slow and tooling is thinner.** A release build of version 0.49 took about
  16 minutes. There are fewer profilers and sanitizers, and compilers are less reliable
  with heavily nested derived types.

**Points for Fortran:**

- **The host compiler does the hard numeric work.** Arrays, intrinsics like `sum` and
  `matmul`, and kinds and numeric semantics all come built in.
- **Formatting comes free.** An internal `WRITE` gives exact Fortran output formatting,
  which C would have to reimplement. That matters for matching gfortran byte for byte.
- **It is self-hosting.** Contributors who know Fortran can work on it, and extension
  modules can be ordinary Fortran.

A rough estimate, not measured: the language accounts for perhaps 1.5–2× in code size and
a large factor in speed, the latter mainly through the value representation, which C
makes much easier to get right. The remaining several-fold gap in coverage per line comes
from the development approach.

## Conclusions

- **If the goal is broad coverage and speed soon,** ofort's C approach is the better bet,
  and it's already ahead.
- **If ffort continues,** the biggest gains would come from changing its design, not its
  language:
  - general mechanisms, such as one procedure-call path, instead of one path per pattern;
  - a compact value representation;
  - fail-closed checking applied in one place, rather than written again for each new
    form.
- **The work could also be split between the two projects.** ofort could aim at
  coverage. ffort's gfortran-oracle testing and strict checking would make a good
  correctness harness for both, starting with importing ofort's test cases as described
  above.
