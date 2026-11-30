# Additional legacy matrix predicate tests

This exercises paired explicit-shape REAL(8) matrix inputs and scalar
elementwise ABS/EPSILON, plus checked full-extent sections with
ANY/ALL and AINT. GNU and ffort run the authored witness; refusal tests
cover a store, an escaping I/O use, and an unsupported section actual.

    python3 tests/legacy_matrix_predicates/test_cli.py --candidate PATH_TO_FFORT --gnu PATH_TO_GFORTRAN
