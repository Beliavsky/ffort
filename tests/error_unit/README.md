# Named ERROR_UNIT transfers

`USE, INTRINSIC :: ISO_FORTRAN_ENV, ONLY: ERROR_UNIT` imports the host
processor's default-integer named constant. The bounded formatted and
list-directed WRITE path can use the direct name, including a local rename.
The host stderr stream stays separate from stdout, including pending
nonadvancing records. The unit name must resolve to the actual visible
intrinsic import; a dynamic or numeric unit is not promoted to host stderr.
The ordinary runtime path for registered virtual units is unchanged.
Derived output, unformatted transfer and connection controls are outside
this addition.

The CLI tests compare independent formatted stdout and stderr streams,
list-directed values, module and local imports, registered virtual output,
and failures for pure and unauthorized-number cases. The nonadvancing TL
fixture preserves the interpreter's existing cursor behavior, which differs
from GNU Fortran on that sequence; pass `--baseline` to compare it with 438.
Run with a serial debug build and:

```text
python3 tests/error_unit/test_cli.py --candidate path/to/ffort --gnu path/to/gfortran
```
