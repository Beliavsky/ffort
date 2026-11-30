# Optional diagnostic-format fixes for archive test copies

Apply each patch with `patch -p1` from the directory containing a **copy**
of the matching archive source. These files are not interpreter patches and
do not need to be applied for the interpreter build.

- `reg_stats-format.patch`: three integer diagnostics must use integer
  edit descriptors. The RGS source list then passes FortFront `--check`.
- `read_matrix_alloc-format.patch`: the rank-one reader's error message
  prints one extent, not two; it also describes the rank-one element
  correctly. The CID source list then passes FortFront `--check`.
- `test_lls-format.patch`: five NOQ problem-dispatch error messages now
  use decimal integer edit descriptors for the problem number. These
  diagnostic-only changes let the archive exercise the original dispatch
  and numerical code rather than stopping on the invalid formats.

These are diagnostic-only source changes, not a relaxation of the
interpreter's format or alias checks.

- `newuoa_test-intents-start.patch` (NWU): on a private copy of the
  CRLF archive source, apply with `patch --binary -p1`. It matches the
  two contained callback signatures to NEWUOA's abstract interface and
  initializes the regression coefficients before the optimizer reads its
  starting point. The original archive is not changed. This is a source
  correctness patch, not an interpreter workaround for the workspace
  association rules.
