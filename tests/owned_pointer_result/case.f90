module storage_factories
    implicit none
contains
    function build(lower,upper) result(r)
        integer, intent(in) :: lower,upper
        real, pointer :: r(:)
        allocate(r(lower:upper))
    end function
    function next(n)
        integer, intent(in) :: n
        integer(8), pointer :: next(:)
        allocate(next(n))
    end function
end module storage_factories
program demo
    use storage_factories, only: build, next
    implicit none
    real, pointer :: p(:)
    integer(8), pointer :: q(:)
    nullify(p)
    p=>build(-2,0)
    if(.not.associated(p).or.lbound(p,1)/=-2.or.ubound(p,1)/=0) error stop 1
    p=[1.0,2.0,4.0]
    print '(f8.2)',sum(p)
    deallocate(p)
    p=>build(1,0)
    if(.not.associated(p).or.associated(p,p).or.size(p)/=0) error stop 2
    deallocate(p)
    if(associated(p)) error stop 3
    q=>next(2)
    q=[4000000000_8,1_8]
    print '(i12)',sum(q)
    deallocate(q)
end program
