# Pending complex-number acceptance cases

These nine programs were taken from the ofort test suite. Each source has one
added introductory comment; the original program is otherwise unchanged.

ffort does not currently support complex variables. These are positive Fortran
acceptance targets for future implementation, not invalid-source tests and not
claims of current support. They are kept separate from `fpm test` and the
maintained acceptance corpus so that importing them does not change existing
pass criteria. No interpreter implementation changes accompany these cases.

## Cases and expected behavior

| Source in `cases/` | Coverage | Expected result when supported |
| --- | --- | --- |
| `xtype_keyword_intrinsic.f90` | Scalar declaration, complex literal, REAL and AIMAG | Real components `3`, `4` |
| `xcomplex_part.f90` | Array `%re`/`%im` reads and assignments | Three `(3,4)` values, then three `3` values and three `4` values |
| `xcomplex_abs.f90` | Elemental ABS | Two `(3,4)` values, then magnitudes `5`, `5` |
| `xcomplex_constructor.f90` | Literals, CMPLX and implied-DO constructors | `(1,2)`, `(3,4)`; then `(1,-1)`, `(2,-2)`, `(3,-3)` |
| `xcomplex_roots.f90` | Complex powers, polar construction and formatted output | Four fourth roots of `(0,16)`; each fourth power is approximately `(0,16)` |
| `xcmplx_array_kind_repro.f90` | Rank-two CMPLX, optional KIND, REAL/AIMAG and shape | Seven true logical results |
| `xnumeric_complex_semantics_pending.f90` | Mixed kinds, multiply/divide, positive/negative powers, CONJG and conjugating DOT_PRODUCT | Nine true logical results across eight records |
| `xmatmul_complex_repro.f90` | Matrix/matrix, matrix/vector and vector/matrix products, including real/complex combinations | Seven true logical results |
| `xio_list_directed_fields_pending.f90` | Internal list-directed complex input and IOSTAT | First record: `T 10 10 -9 30 -9 -9`; then three true logical results |

Compare numeric values with an appropriate tolerance rather than requiring GNU's
exact list-directed spacing. The roots example prints four decimal places and
exercises formatting as well as arithmetic. For that example, the root phases
divided by pi are approximately `0.125`, `0.625`, `1.125`, `1.625`, and the
root magnitudes are `2`.

The mixed-kind case uses REAL32/REAL64 from ISO_FORTRAN_ENV; the matrix and CMPLX
cases use `kind(1.0d0)`. None of the imported programs requires complex kind 16,
an external BLAS/LAPACK library, input files or interactive input. The input case
also exercises repetition, null fields and slash termination for integer input.

## Run a reference case

From the repository root, using GNU Fortran in PowerShell:

```powershell
New-Item -ItemType Directory -Force build/ofort-complex | Out-Null
gfortran -std=f2018 -pedantic-errors -fcheck=all tests/ofort_complex/cases/xcomplex_abs.f90 -o build/ofort-complex/xcomplex_abs.exe
if ($LASTEXITCODE -ne 0) { throw 'Reference compilation failed' }
& ./build/ofort-complex/xcomplex_abs.exe
```

Check the same source with ffort:

```powershell
fpm run fortfront-interpreter -- --check tests/ofort_complex/cases/xcomplex_abs.f90
```

Until complex declarations are supported, ffort should reject these programs
with exit status 1 and no program output in both check and run modes. Rejection
only records the current unsupported boundary; it does not satisfy the positive
acceptance targets above. Some programs may encounter another unsupported
construct before their complex declaration.

Additional ofort cases involving complex pointers, derived components,
ASSOCIATE, DATA, implicit typing or kind 16 are deliberately deferred to keep
this initial collection focused.
