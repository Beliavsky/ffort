# Optional delimiter on module access lists

A bare `PUBLIC` or `PRIVATE` statement selects the module's default
accessibility. Named access lists can include or omit `::`; both forms
use the same visibility validation. Empty lists following `::`, repeated
default declarations, and repeated accessibility declarations of a name
remain errors.

With a serial debug build, run:

```text
python3 tests/optional_access_delimiter/test_cli.py --candidate path/to/ffort --gnu path/to/gfortran
```
