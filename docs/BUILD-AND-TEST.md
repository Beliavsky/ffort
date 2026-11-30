# FortFront: build-and-test edition

This is a standalone source distribution, not a patch. It does not require the full
checkpoint, a network connection for dependency resolution, or a prebuilt ffort.
See the included `DELIVERY-*.md` for this checkpoint's changes and verification.
The ZIP contains sources and tests, not an executable or the external test corpus.

## Build

Install fpm, GNU Fortran, and a C compiler, then open a terminal in this directory.
Run the compilers serially to limit peak memory:

- Windows Command Prompt: `set OMP_NUM_THREADS=1`
- PowerShell: `$env:OMP_NUM_THREADS = '1'`
- Bash: `export OMP_NUM_THREADS=1`

```text
fpm build --profile debug
fpm run fortfront-interpreter --profile debug -- --repl
```

At the REPL, enter `2+3`, then `integer, parameter :: n = 10`, then `n`.
The two queries print `5` and `10`. Next enter `real :: x(n)`,
`call random_number(x)`, and `sum(x)/n` to print the sample mean.
You can add a fixed rank-one default INTEGER, REAL, or LOGICAL array
with constant bounds to a retained session without rerunning earlier
statements. Enter `.quit!` to leave without saving the source buffer. FPM names the executable
`fortfront-interpreter` (`.exe` on Windows). You can copy it as `ffort.exe`.
To pass a source list, put its paths after `--`, with module sources first.

## Test

The complete native `test/` source directory is included.
`fpm test --profile debug` can require considerably more storage than the
interpreter build, since it links many executables. On Linux with GNU Fortran,
`python3 scripts/verify_native_shared.py` after the debug build links the native
tests against one shared library instead. That helper is not for Windows.

Start with the Python CLI checks to test the executable without building the
native test executables. They require Python 3 and a path to the built interpreter. The three
commands below use `<ffort>` as a placeholder for that path:

```text
python tests/fixed_form/test_cli.py --candidate <ffort>
python tests/ordered_multifile/test_cli.py --candidate <ffort>
python tests/repl/test_expressions.py --candidate <ffort> --report repl-expressions.json
```

The matrix regression in `tests/imported_compound_matrix_bounds/` additionally
uses `--gnu <gfortran>` and `--report <path>`. The full historical certification
script is intentionally not included; it requires the larger archive's fixtures.

## Storage versus memory

A smaller ZIP saves download and extraction space. It does not, by itself, reduce
the memory GNU Fortran needs to compile the same modules. Build on a disk-backed
workspace, keep compiler jobs serial, and reuse unchanged build objects when
iterating. If a serial build still lacks RAM, a machine with more free memory
is the quickest remedy. Reducing peak compiler memory in the project itself
would require measuring and then splitting the largest modules.

## Assumed-size compatibility

A required numeric vector dummy `a(*)` can be read by element or by a section
with an explicit upper endpoint, for example `a(1:n)`. Vector subscripts are
also supported on this read-only path. The caller supplies a matching whole
private rank-one array. The interpreter checks selected indices against the
available storage; it does not give the dummy a Fortran-visible upper bound.
An omitted `INTENT` is allowed for the supported read-only procedure body.
An unbounded whole-array reference or a triplet like `a(1:)` is rejected.
`CLASS(*)` (unlimited polymorphism) is not supported.

For formatted `OPEN` with explicit `STATUS='OLD'` and no `ACTION` or `POSITION`,
ffort defaults to read-only access. The file must already exist as an authorized
virtual resource (for example, via `--resource NAME=PATH`). This form does not
create or write a file. Specify `ACTION` explicitly when portable access modes
matter; other Fortran processors may choose different defaults.

Advancing list-directed external READ can populate an owned numeric matrix
row or column with one implied DO, for example `read(unit,*) (a(i,j),j=1,n)`,
starting at 1 with the default step. Fixed-format input also supports
literal `(nX,rAw/)` for an owned CHARACTER vector and `(Aw,rIw)` for a
CHARACTER scalar or local vector element followed by an INTEGER matrix line.
Here `n`, `r` and `w` stand for explicit positive decimal numbers. The repeat
count must match the loop extent; general format reversion is not enabled.
The trailing slash reads and skips one additional record before returning.

External routines can use an explicit unrenamed `USE module, ONLY: procedure`
to call a directly declared public module function, subroutine or named module
generic. The module must precede the external routine. The usual argument and
effect checks apply. A `USE` in the main program is not visible inside an
external routine. An external routine's own imported default-kind constant can
appear in a `LOGICAL(kind_name)` declaration. A supported external routine
can host an internal procedure through `CONTAINS`; the child shares the
host’s eligible lexical data and imported constants, not the main program’s
scope. `KIND((real,imag))` works with literal numeric parts before the
frontend’s full type-annotation pass.

A standalone subroutine can import the explicit interface of another
bundled standalone scalar INTEGER/REAL subroutine using an unrenamed
`USE module, ONLY: name`, including keyword calls. Interface and definition
must agree. A main program or a standalone subroutine can also use an
unrenamed named external generic whose entire overload set is bundled.
Required overloads may use different dummy names at an ordinal slot if
shared names never move between slots and the type/kind/rank profiles
are distinct. Keywords are matched against each overload's own names.
For a named external subroutine with a rank-one numeric input and a
rank-one INTEGER output, a standalone subroutine may forward an owned
assumed-shape input snapshot to the read-only formal and receive the
result in a separate private fixed or automatic array.
An exact unnamed module interface with one required rank-one REAL
`INTENT(INOUT)` dummy also accepts a standalone caller's whole matching
`INTENT(INOUT)` snapshot. Copy-out updates that private activation first;
the outer call still checks and copies back only its original argument
footprint. The forwarded actual cannot be a section, pointer or target.
A standalone nonrecursive function without a purity prefix can use a function
overload group through its own explicit, unrenamed `USE ... ONLY` import.
Supported function specifics have scalar INTEGER or REAL results and required
scalar INTEGER or REAL `INTENT(IN)` arguments. Type and kind must match
exactly. The function result type does not participate in overload selection.
The generic name must be imported in the calling program unit. External
INTEGER/REAL functions may also return a rank-one explicit-shape result
declared with upper bound `SIZE(x)`, where `x` is one of the required
rank-one assumed-shape `INTENT(IN)` dummies. Bind through an exact earlier
module interface. Input dummies are required scalar or rank-one INTEGER/REAL.
Whole arrays, sections, and checked arithmetic, MERGE, and PACK temporaries
are read-only; result storage belongs to the invocation, including results of
size zero. In an ordinary external function of this profile, private fixed
SAVE arrays can use the same checked cell and contiguous REAL section
assignments as scalar-result functions. A direct numeric WHERE right-hand
side may gather from a private rank-one table with a rank-one integer
subscript: only indices at active mask positions are evaluated and checked.
These gather and input rules do not by themselves permit non-PURE calls
inside WHERE. A non-PURE external vector function on a WHERE right-hand
side has a separate closed effect check. An exact external interface may
have a final REAL OPTIONAL INTENT(OUT) dummy when it is omitted at every
supported call; present outputs are not handled by that lane.

A MAIN program may call a bundled standalone subroutine with assumed-shape
rank-one or rank-two REAL or INTEGER arguments through an exact unnamed
interface exported by an earlier module. Use the `DIMENSION` attribute on
the prototype. A bare local array or a full-rank section with implicit
unit stride can be passed; read-only rank-one actuals can use other strides.
Writable destinations must have distinct fixed local backing storage.
Pointer and TARGET associations, overlapping owners, rank-reducing sections,
and writable strided sections are not admitted by this path. Scalar arguments
still require exact type and kind, and writable scalars must be bare variables.
The array interface may also carry a default-kind LOGICAL scalar argument.

Exact external subroutine interfaces now also accept rank-one or rank-two
COMPLEX(4/8) assumed-shape dummies. A named nested call can use a whole owned
local allocatable or an initialized required writable complex vector
snapshot, not the original caller's allocation. A MAIN-contained routine
can use its host's exact interface for local automatic complex arrays or
unit-stride sections, and for compatible required read-only formals. Writable
alias, pointer, TARGET and lifetime restrictions still apply.
Read-only scalar functions internal
to MAIN can use scalar arithmetic intrinsics and accept ordinary local numeric
array elements by value when their dummies omit `INTENT`.
`WHERE` and `ELSEWHERE` constructs retain their complete bodies inside
counted `DO` and `DO WHILE` loops. Standalone routines can consume an array
result from their own explicitly imported module generic.

Advancing reads from bound formatted files support the literal `(Iw,...)`
format with one positive-width integer field per distinct writable scalar
integer variable, optionally followed by one widthless `A` for a scalar
character destination. Both integer kinds can be mixed. `READ(*,*)` supports a
list of distinct writable local scalars of the built-in types. `IOSTAT` is
optional on both paths. The fixed format does not support repetition, reversion
or additional descriptor combinations. The scalar standard-input path does not
yet support array targets or an `END=` label. A literal `(Aw)` format can
read a scalar CHARACTER or a supported, directly indexed CHARACTER element.
Its positive width is bounded to 65,536 characters.

List-directed READ from a bound file supports one rank-one or two nested
rank-two implied-DO loops into fixed local REAL/INTEGER storage, with start 1,
implicit unit stride, and direct counter subscripts. Both matrix axis orders,
local integer limits, IOSTAT, repeat values, nulls, and slash are supported.
This is not yet a general formatted or mixed-list implied-DO implementation.

## Numerical Recipes F90 verification

Neither the book's source nor its data is in this checkpoint. With the original
2.10a ZIP and the GNU tools on your path, run:

```text
python scripts/nr90_reference.py <nr.zip> --gnu gfortran --candidate <ffort> --smoke-inputs --json nr90-results.json
```

The reference harness compiles the recipe objects, links the example drivers,
and uses the GNU link map plus module dependencies to reconstruct each example's
source list. It reports GNU build/run and ffort check/run separately. A zero exit
status is a smoke test, not proof of numerical agreement. The JSON additionally
records exact whitespace-normalized stdout matches when both executables run.
`--inputs DIRECTORY` overrides any driver's stdin with its matching `.in` file.
For five drivers that GNU rejects because their EOF labels occur after
`CONTAINS`, `--fix-eof-labels` tests a transparent correction in temporary copies
and marks the affected rows. By default it checks the original source as-is.
Use only a trusted archive; the reference step runs native GNU executables.

To compare the currently verified unchanged drivers with gfortran and
exercise the unchanged `JULDAY` year-zero error path, run:

```text
python scripts/test_nr90_original_drivers.py <nr.zip> --gnu gfortran --candidate <ffort>
```

Add `--include-sor` to also verify the unchanged XSOR driver, which passes
with `--max-steps 10000000` in ffort. The CLI default budget is unchanged.
Use `--only xlubksb xmemcof xqrdcmp` to check just those unchanged drivers.

The unchanged Numerical Recipes F90 random generator deliberately relies on
signed 32-bit overflow. To check its scalar/vector replay, seed states and
single-precision output against GNU's `-fwrapv` reference, run:

```text
python scripts/test_nr90_ran_state.py <nr.zip> --gnu gfortran --candidate <ffort> --candidate-wrap-int32
```

This passes `--wrap-int32` to ffort in batch mode. It changes only runtime
binary INTEGER(4) addition, subtraction and multiplication. Without the
option, the original generator stops at its intentional overflow test.


To test the unchanged `CALDAT` recipe and its original explicit interface in
isolation, run:

```text
python scripts/test_nr90_caldat.py <nr.zip> --gnu gfortran --candidate <ffort>
```

This uses an independent driver with six known dates, not the archive's
`XCALDAT` driver or the complete `NR` module.

To test all five original array-pointer resize routines in isolation, run:

```text
python scripts/test_nr90_resize.py <nr.zip> --gnu gfortran --candidate <ffort>
```

The script extracts the unchanged rank-one REAL, INTEGER, and CHARACTER(1)
routines, both rank-two numeric routines, and their error helper into a
temporary module. The driver tests growth, shrinkage, transfer into a
different pointer, rectangular intersection copies, and empty dimensions.
This does not compile the entire shared utility module.

To compare both original INDEXx overloads on a 17-key partition case:

```text
python scripts/test_nr90_indexx.py <nr.zip> --gnu gfortran --candidate <ffort> --direct-only
```

The probe checks the exact permutation and verifies that both input arrays
are unchanged. Without `--direct-only` it also checks SORT2's associated
payload permutation.

To time the same unchanged REAL INDEXx implementation on 3,000 unique keys,
checking the expected permutation summary:

```text
python scripts/benchmark_nr90_indexx.py <nr.zip> --candidate <ffort> --baseline <older-ffort>
```

The result includes startup, parsing, and interpretation. Use matching build
flags and similar CPU load to compare candidates.

The original complex polynomial routines can also be tested in isolation:

```text
python scripts/test_nr90_poly_complex.py <nr.zip> --gnu gfortran --candidate <ffort>
```

This compares both original complex polynomial routines on empty, small, and
workspace-using coefficient vectors.

To test the masked single- and double-precision polynomial routines with
their original PACK/UNPACK code:

```text
python scripts/test_nr90_poly_masked.py <nr.zip> --gnu gfortran --candidate <ffort>
```

The driver covers mixed, all-false, and all-true masks. All three scripts
above accept `--whole-module` to use the complete original NRUTIL module
instead of the extracted routines.

The declaration check also supports `--extended`, which includes BCUCOF,
BCUINT, and the named external generic blocks through BICO.

Use `--callbacks` to extend the original declaration check through
CHEBFT, including scalar and array-valued callbacks and subroutine
callbacks. This does not require or call their implementations.

Use `--attributes` for a longer declaration check through IGRAY. This
covers CHARACTER lengths, POINTER or TARGET formals, and OPTIONAL
arguments with the original source order. It does not invoke any of
the declared procedures.

Use `--recursive` to check through INDEXX, or `--extents` to include
INTERP and its result bounds. Both are declaration checks only.

Use `--nested` to check the original nested callback declarations through
ODEINT.

Use `--whole` to verify the complete original NR declaration module.
This brings in all signatures without pretending that every procedure
implementation is linked or callable.

The first two complete original example drivers can be verified with:

```text
python scripts/test_nr90_original_drivers.py <nr.zip> --gnu gfortran --candidate <ffort>
```

This compares byte-for-byte output for XPROBKS and exact numerical
values for all 13 reported quantities in XMACHAR.

### Legacy statement functions

A named main program may define a statement function just after the
declarations and before executable statements, for example
`f(x) = x*x + sin(x)`. The current subset requires one explicitly declared
scalar REAL dummy and an explicitly declared scalar REAL result. The body
can use the dummy, numeric literals, arithmetic and a short list of scalar
math intrinsics; the single positional actual must match the dummy's kind.
The actual is evaluated once and does not alter the same-named main-program
variable. Array assignments after the declarations still use ordinary
subscripts. This is not general statement-function or REPL support.

The unmodified Numerical Recipes XSTOERM example can be checked and run
against gfortran along with the ODE routine tests:

```text
python scripts/test_nr90_ode.py <nr.zip> --gnu gfortran --candidate <ffort>
```

### Module workspace in standalone subroutines

An ordinary standalone subroutine can import directly declared public
rank-one and rank-two ALLOCATABLE REAL arrays (kind 4 or 8) via `USE, ONLY`.
A bare `USE` is also supported for a workspace module whose other exports
are supported constants. When such a module itself imports a constants
module, the subroutine must already have an explicit, earlier bare `USE`
of that same constants module. Reallocation updates the shared module
storage, without copying it at call entry. Existing capacity and argument
alias checks are unchanged.

### Private lexical scratch in array functions

A direct internal rank-one REAL function can update its ordinary,
nonrecursive rank-one REAL parent's private scratch: explicit INTEGER
scalars (including a counted DO control) and rank-one ALLOCATABLE REAL or
LOGICAL arrays. Operations are direct whole-variable assignments and
ALLOCATE/DEALLOCATE with simple bounds and no status arguments. Captures
must belong to the active calling parent. TARGET, POINTER, SAVE, dummy
arguments and result variables are not scratch. The array capacity check
includes other live arrays in that parent, and the child may not write
a DO control that is still active in the caller.

An ordinary internal REAL array function can also inherit an explicit,
unrenamed `USE, ONLY` of a unary external REAL vector generic from its
standalone lexical parent. The vector argument is read only and the result
extent is `SIZE` of that argument. A scalar overload can coexist with the
vector overload. For checked read-only assumed-shape vector arguments in
named external interfaces, calls use the interface's dummy keyword rather
than the spelling of the implementation's local dummy.

`SCALE` is elemental for supported REAL and INTEGER kinds. Either argument
may be scalar or an array of rank one through three. Two arrays must
conform. Overflow is still diagnosed for each evaluated element.

### Scoped external calls with two REAL vector outputs

An ordinary standalone subroutine can import a direct external interface
for the required signature INTEGER scalar IN, REAL scalar IN, and three
same-kind rank-one assumed-shape REAL arguments (IN, OUT, OUT).
All three array actuals must be distinct whole arrays in the caller's
scope, using its own storage or the existing checked dummy staging.
No pointer, target, section or writable expression is admitted by this
path. This covers the call to PZEXTR inside Numerical Recipes BSSTEP.

### Module-owned REAL pointer arrays

Ordinary subroutines in the defining module can allocate and deallocate
their rank-one and rank-two REAL pointer arrays, assign their elements
or contents, and NULLIFY a descriptor that does not own an allocation.
A main program can read the data through a direct, unrenamed `USE, ONLY`
binding. The arrays keep their storage across calls. They cannot be
reassociated with another target or passed as pointer descriptors.

### Saved matrices in WHERE and scalar relay inputs

A single-line rank-two `WHERE` can update a fixed, owner-local REAL SAVE
matrix in an ordinary subroutine. Only selected elements are written.
The expression may use checked module math functions returning matrices.
Their storage and external effects must be confined to their validated
bodies. Elemental operations still honor the active mask, while
nonelemental functions receive fully evaluated arguments.

An explicitly scoped derivative relay can receive a cell of the caller's
fixed INTEGER SAVE vector as a read-only scalar input. The cell's
ordinary bounds and definition checks still apply. This is not writable
association and the saved backing is not shared with the callee.
