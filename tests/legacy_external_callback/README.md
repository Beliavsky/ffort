# Legacy external callback tests

Run `python3 tests/legacy_external_callback/test_cli.py --candidate PATH_TO_FFORT --gnu PATH_TO_GFORTRAN`.
The positive examples run in both interpreters and the negative examples run
only in ffort. The prefix case leaves an unused tail undefined deliberately;
the callback must read a prefix in storage order even with a nondefault
lower bound. The Hessian case checks the four matrix entries and that the
point is restored after the finite-difference perturbations.
