# Omitted-INTENT LOGICAL output of a legacy matrix predicate

The bounded legacy signature is a bundled standalone subroutine taking two
default-integer dimensions, a matching explicit-shape REAL(8) matrix, and a
default LOGICAL scalar. The body has one direct assignment of a checked
ANY/ALL matrix expression to that scalar, with an optional trailing RETURN.
The caller supplies a distinct, definable, ordinary scalar. Uninitialized
incoming state is not read, and normal return commits the checked result.
Other omitted-INTENT LOGICAL write patterns are not added here.

Run:

    python3 tests/legacy_logical_matrix_output/test_cli.py --candidate path/to/ffort --gnu path/to/gfortran
