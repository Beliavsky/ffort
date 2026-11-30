program main
    implicit none
    real, pointer :: p(:)
    real(8), pointer :: q(:)
    integer(8), pointer :: ix(:)
    integer :: stat, n
    n=3
    nullify(p)
    if (associated(p)) error stop 1
    allocate(p(-2:n-4),stat=stat)
    if (stat/=0.or..not.associated(p).or..not.associated(p,p)) error stop 2
    p=[1.25,2.5]
    if(lbound(p,1)/=-2.or.ubound(p,1)/=-1) error stop 3
    print '(2f8.2)',p
    deallocate(p,stat=stat)
    if(stat/=0.or.associated(p)) error stop 4
    allocate(q(0))
    if(.not.associated(q).or.associated(q,q).or.size(q)/=0) error stop 5
    deallocate(q,stat=stat)
    if(stat/=0.or.associated(q)) error stop 6
    allocate(ix(1))
    ix(1)=3000000000_8
    print '(i12)',ix
    deallocate(ix)
end program
