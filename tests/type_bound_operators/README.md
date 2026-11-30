# Scalar type-bound operators

A derived type may declare, for example:

    procedure, private :: shift => add_seconds
    generic :: operator(+) => shift

The accessibility of a generic is independent of the specific binding.
The generic may be used with a visible operand type without importing an
ordinary module-level `operator(+)` interface. The private specific
remains unavailable through an ordinary external member call. This
release covers binary operators between scalar operands, with the
owner's CLASS receiver first, default PASS, and exact argument kinds.
Repeated single-specific declarations for one symbol can distinguish
the type or kind of the second operand. It does not add inherited or
polymorphic dynamic dispatch, ELEMENTAL specifics, NOPASS, named PASS,
or unary/type-bound custom operators.

Run the focused suite with a Linux GNU Fortran debug build:

    python3 tests/type_bound_operators/test_cli.py --candidate path/to/ffort --gnu path/to/gfortran

Positive authored cases are compared against GNU execution. Negative
cases are checked against GNU syntax diagnostics. No original
archive programs are executed by this test.
