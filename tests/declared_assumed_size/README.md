# Declared assumed-size arrays and follow-on regressions

Run the CLI checks with both an ffort executable and GNU Fortran available:

```
python tests/declared_assumed_size/test_cli.py --candidate <ffort> --gnu <gfortran>
```

Positive cases compare output with GNU Fortran. The two out-of-range tests
exercise interpreter runtime diagnostics, since an assumed-size dummy has
no language-level upper bound but the interpreter knows its backing length.
Other negative cases exercise unsupported unlimited polymorphism, a missing
triplet upper endpoint, an unbounded whole-array reference, and a body that
cannot establish the read-only effect of its unannotated dummy.
