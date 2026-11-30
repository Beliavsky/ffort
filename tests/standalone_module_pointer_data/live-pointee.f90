module storage
    implicit none
    private
    public :: initialized, fill_state, finish_state, harvested, input
    integer :: initialized=0
    integer, pointer, save :: owner(:,:), input(:), harvested(:)
contains
    subroutine fill_state()
        allocate(owner(2,2))
        allocate(harvested(2))
        owner(:,1)=[1,3]
        owner(:,2)=0
        input=>owner(:,1)
        initialized=1
    end subroutine
    subroutine finish_state()
        if(any(owner(:,1)/=[2,4]))error stop 1
        deallocate(owner,harvested)
        nullify(owner,harvested,input)
    end subroutine
end module
subroutine get_values(first,second)
    use storage, only: initialized, fill_state, harvested, input
    implicit none
    integer, intent(out) :: first,second
    integer :: n,out(2)
    n=size(out)
    if(initialized==0)call fill_state()
    harvested(1:n)=input(1:n)
    where(input(1:n)>2)harvested(1:n)=10*input(1:n)
    out=harvested(1:n)
    first=out(1)
    second=out(2)
    input(1:n)=input(1:n)+1
end subroutine
program probe
    use storage, only: finish_state
    implicit none
    integer :: first,second
    call get_values(first,second)
    print '(2i4)',first,second
    call finish_state()
end program
