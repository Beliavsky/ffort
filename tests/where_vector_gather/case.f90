program witness
    implicit none
    real :: table(4), out(4)
    integer :: idx(4)
    logical :: mask(4)
    table(:3)=[11.0,22.0,33.0]
    idx(1)=1
    idx(2)=100
    idx(3)=3
    ! idx(4) and table(4) remain undefined.
    mask=[.true.,.false.,.true.,.false.]
    out=-1.0
    where (mask) out=table(idx+0)
    if (any(out/=[11.0,-1.0,33.0,-1.0])) error stop 1
    mask=.false.
    where (mask) out=table(idx)
    if (any(out/=[11.0,-1.0,33.0,-1.0])) error stop 2
    print '(4f7.1)',out
end program
