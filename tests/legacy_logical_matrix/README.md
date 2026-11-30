# Logical external functions with explicit-shape REAL(8) matrices

The GNU Fortran and interpreter witness checks scalar nested DO loops,
unlabelled EXIT, local logical state, zero extents, default dummy bounds
with a nondefault-lower-bound actual, and read-only association. Rejection
checks cover stores or output in the function and insufficient backing.

    python3 tests/legacy_logical_matrix/test_cli.py --candidate PATH_TO_FFORT --gnu PATH_TO_GFORTRAN
