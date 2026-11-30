"""Direct recursive calls into disjoint strided rank-one OUT snapshots."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
compiler = args.gnu.resolve()
candidate = args.candidate.resolve()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as directory:
    p = Path(directory) / "recursive.f90"
    ref = Path(directory) / "reference"

    def run(*argv):
        return subprocess.run(argv, cwd=directory, capture_output=True, text=True, timeout=30)

    for variant in (source, source.replace("interface\n", "interface scatter\n", 1)
                                  .replace("only: spread", "only: scatter")
                                  .replace("call spread(left,mid,right,seed,value)",
                                           "call scatter(left,mid,right,seed,value)")):
        p.write_text(variant, encoding="ascii")
        g = run(compiler, "-std=f2018", "-fcheck=all", p, "-o", ref)
        assert g.returncode == 0, g
        g, f = run(ref), run(candidate, p)
        assert g.returncode == f.returncode == 0 and not f.stderr and g.stdout == f.stdout, (g, f)

    for wrong in (
        source.replace("call spread(ll,dd,rr,ss,value(2:n:2))", "call spread(ll,dd,rr,ss,value(2:n:1))"),
        source.replace("call spread(left,mid,right,seed,value)", "call spread(left,mid,right,seed,mid)"),
        source.replace("n=size(mid)", "print *, 999\n    n=size(mid)"),
        source.replace("value=seed", "mid=seed", 1),
        source.replace("call spread(ll,dd,rr,ss,value(2:n:2))", "call spread(ll,dd,rr,ss,value(2:n:2))\n"
                       "        call spread(ll,dd,rr,ss,value(2:n:2))"),
    ):
        p.write_text(wrong, encoding="ascii")
        f = run(candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and "Fortran runtime error" not in f.stderr, f

    mismatched = source.replace("call spread(ll,dd,rr,ss,value(2:n:2))",
                                "call spread(ll,dd,rr,ss,value(2:n-2:2))")
    p.write_text(mismatched, encoding="ascii")
    f = run(candidate, p)
    assert f.returncode != 0 and not f.stdout and "section must shrink and match the primary input" in f.stderr, f

    # Feed a distinct serial base case through its actual explicit interface.
    # Entry vectors are sections, so the sentinels outside the OUT footprint
    # must survive every recursive value-result association.
    serial_api="""module base_interface
    implicit none
    interface
        subroutine initialize_leaf(left,mid,right,seed,value)
            implicit none
            real, intent(in) :: left(:),mid(:),right(:),seed(:)
            real, intent(out) :: value(:)
        end subroutine
    end interface
end module
subroutine initialize_leaf(left,mid,right,seed,value)
    implicit none
    real, intent(in) :: left(:),mid(:),right(:),seed(:)
    real, intent(out) :: value(:)
    integer :: k
    do k=1,size(seed)
        value(k)=100.0+seed(k)
    end do
end subroutine

"""
    with_leaf=serial_api+source.replace(
        "\nrecursive subroutine spread(left,mid,right,seed,value)\n",
        "\nrecursive subroutine spread(left,mid,right,seed,value)\n    use base_interface, only: initialize_leaf\n",1
    ).replace("        value=seed","        call initialize_leaf(left,mid,right,seed,value)",1)
    with_leaf=with_leaf.replace(":: left(9),mid(9),right(9),seed(9),value(9)",":: left(9),mid(9),right(9),seed(9),value(11)")
    with_leaf=with_leaf.replace("    call spread(left,mid,right,seed,value)","""    value=-99.0
    call spread(left(1:9),mid(1:9),right(1:9),seed(1:9),value(2:10))""")
    with_leaf=with_leaf.replace("(9f6.1)","(11f7.1)")
    p.write_text(with_leaf,encoding="ascii")
    g=run(compiler,"-std=f2018","-fcheck=all",p,"-o",ref)
    assert g.returncode==0,g
    g,f=run(ref),run(candidate,p)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.split()==["-99.0","7.0","8.0","9.0","10.0","11.0","12.0","13.0","108.0","15.0","-99.0"]

    p.write_text(with_leaf.replace("    do k=1,size(seed)","    print *, 956\n    do k=1,size(seed)"),encoding="ascii")
    f=run(candidate,"--check",p)
    assert f.returncode!=0 and not f.stdout,f
