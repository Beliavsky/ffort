module payload_resize
    implicit none
contains
    function grow(p,n) result(new)
        real, pointer :: p(:), new(:)
        integer, intent(in) :: n
        integer :: stat, k
        allocate(new(n),stat=stat)
        if (stat/=0) error stop 1
        if (.not.associated(p)) return
        k=min(size(p),n)
        new(1:k)=p(1:k)
        deallocate(p)
    end function
end module

program test
    use payload_resize
    implicit none
    real, pointer :: p(:), q(:)
    integer :: status
    nullify(p)
    nullify(q)
    p=>grow(p,3)
    p=[1.,2.,3.]
    p=>grow(p,5)
    if(any(p(1:3)/=[1.,2.,3.])) error stop 2
    p(4:5)=[4.,5.]
    q=>grow(p,2)
    if(associated(p).or..not.associated(q)) error stop 3
    if(size(q)/=2.or.any(q/=[1.,2.])) error stop 4
    if(.not.associated(q,q)) error stop 6
    q=>grow(q,0)
    if(.not.associated(q).or.size(q)/=0) error stop 5
    if(associated(q,q)) error stop 7
    deallocate(q,stat=status)
    if(status/=0.or.associated(q)) error stop 8
    q=>grow(q,1)
    q=19.0
    print '(f5.1)', q(1)
    deallocate(q)
end program
