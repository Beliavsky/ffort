"""Verify exclusive rank-one and rank-two REAL workspace resize."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source=Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    p=Path(cwd,"witness.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=60)

    p.write_text(source, encoding="ascii")
    g=run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu")
    assert g.returncode==0, g
    g=run("./gnu")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout, (g,f)
    assert f.stdout.splitlines()[0]==f.stdout.splitlines()[2], f

    # Group ordinals can collide numerically with unrelated POINTER
    # expression IDs; they must not enter expression validation.
    grouped=source.replace("allocate(points(2))\n    allocate(states(2,2))","allocate(points(2),states(2,2))")
    grouped=grouped.replace("deallocate(points)\n    deallocate(states)","deallocate(points,states)")
    p.write_text(grouped, encoding="ascii")
    built=run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu_group")
    assert built.returncode==0, built
    g=run("./gnu_group")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout, (g,f)

    start=source.index("    points=>resize(")
    stop=source.index("    print ",start)
    payload="".join("    "+line+"\n" for line in source[start:stop].splitlines())
    child=source[:start]+"    call increment()\n"+source[stop:]
    at=child.index("end subroutine",child.index("subroutine advance()"))
    child=child[:at]+"contains\n    subroutine increment()\n"+payload+"    end subroutine\n"+child[at:]
    p.write_text(child, encoding="ascii")
    built=run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu_child")
    assert built.returncode==0, built
    g=run("./gnu_child")
    f=run(args.candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout, (g,f)

    # A child cannot allocate its parent's module owner directly. Its
    # separate proof only grants replacement and ordinary value stores.
    bad_child=child.replace("    subroutine increment()\n","    subroutine increment()\n        allocate(spare(2))\n",1)
    p.write_text(bad_child,encoding="ascii")
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout, f

    # The detaching child must still count its live parent's own arrays.
    full_child=child.replace("    nullify(points,states,spare)",
                             "    real :: scratch(800000)\n    nullify(points,states,spare)")
    full_child=full_child.replace("resize(points,2*size(points))","resize(points,250000)")
    p.write_text(full_child,encoding="ascii")
    f=run(args.candidate,p)
    assert f.returncode!=0 and not f.stdout and "total array element limit" in f.stderr.lower(), f

    # This route never assigns a view or steals another module owner.
    for replacement in ("points=>spare", "points=>resize(spare,2)", "points=>resize(points,size(points,2))"):
        p.write_text(source.replace("points=>resize(points,2*size(points))",replacement), encoding="ascii")
        f=run(args.candidate,"--check",p)
        assert f.returncode!=0 and not f.stdout and "same-owner resize" in f.stderr.lower(), f

    # Allocated tail is not implicitly initialized by transfer.
    p.write_text(source.replace("    points(3:4)=[30.0,40.0]\n",""), encoding="ascii")
    f=run(args.candidate,p)
    assert f.returncode!=0 and not f.stdout and "uninitialized" in f.stderr.lower(), f

    # Keep the global capacity bound even when the prior buffer is detached.
    p.write_text(source.replace("2*size(points)", "1000000*size(points)"), encoding="ascii")
    f=run(args.candidate,p)
    assert f.returncode!=0 and not f.stdout and "limit" in f.stderr.lower(), f
