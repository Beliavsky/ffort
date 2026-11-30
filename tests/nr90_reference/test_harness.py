"""Test the example harness independently of the external source archive."""
from pathlib import Path
import importlib.util
import tempfile
from warnings import catch_warnings, simplefilter
from zipfile import ZipFile

path = Path(__file__).resolve().parents[2] / "scripts" / "nr90_reference.py"
spec = importlib.util.spec_from_file_location("nr90_reference", path)
nr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(nr)

with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    driver = work / "xgauher.f90"
    original = (b"program xgauher\r\nread(*,*,END=99) n\r\ncontains\r\n"
                b"subroutine foo\r\nend subroutine\r\n99\tend program xgauher\r\n")
    driver.write_bytes(original)
    assert nr.relocate_eof_label(driver)
    expected = original.replace(b"contains", b"99\tCONTINUE\r\ncontains", 1)
    assert driver.read_bytes() == expected.replace(b"99\tend", b"\tend", 1)
    try:
        nr.relocate_eof_label(driver)
    except ValueError:
        pass
    else:
        raise AssertionError("do not reinterpret files already corrected")
    archive = work / "source.zip"
    with ZipFile(archive, "w") as z:
        z.writestr("f90/examples/demo.f90", "end program\n")
        z.writestr("f90/data/INPUT.DAT", b"reference bytes\x00")
        z.writestr("f90/recipes/../../forbidden.f90", b"invalid")
    target = work / "out"
    nr.extract(archive, target)
    assert (target / "f90/data/INPUT.DAT").read_bytes() == b"reference bytes\x00"
    assert not (target / "forbidden.f90").exists()
    with catch_warnings(), ZipFile(archive, "a") as z:
        simplefilter("ignore", UserWarning)
        z.writestr("f90/examples/demo.f90", "end program\n")
    try:
        nr.extract(archive, target)
    except ValueError:
        pass
    else:
        raise AssertionError("duplicate source must be rejected")

assert list(nr.ordered_layers({"first", "second"}, {"first": set(), "second": {"first"}})) == [["first"], ["second"]]
assert nr.LIBRARY_MEMBER.findall("C:/with spaces/recipes.a(foo.o) path\n") == ["foo"]
print("PASS Numerical Recipes harness: ordered source, link-map, archive and optional correction guards")

assert nr.abort_markers(b" ordinary output mentions nrerror:", b"STOP program terminated by assertion-like") == []
assert nr.abort_markers(b" NRERROR: requested failure\r\n", b"STOP program terminated by assert_eq2\n") == [
    "NRERROR: requested failure", "STOP program terminated by assert_eq2"
]
