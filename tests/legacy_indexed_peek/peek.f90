program test_peek
    implicit none
    real(8) :: values(5)
    integer :: indexes(4), chosen
    values=[3d0,8d0,4d0,2d0,11d0]
    indexes=[5,2,3,-9]
    call pick(2,values,indexes,chosen)
    if(chosen/=5.or.any(indexes/=[5,2,3,-9])) stop 1
    print *,chosen
    values(1)=-1d0
    indexes(1)=2
    call pick(1,values,indexes,chosen)
    if(chosen/=2.or.values(1)/=-1d0) stop 2
    print *,chosen
end program

subroutine pick(n,values,indexes,selected)
    implicit none
    integer :: n
    real(8) :: values(*)
    integer :: indexes(n)
    integer :: selected
    call diagnose(values(1))
    selected=indexes(1)
end

subroutine diagnose(value)
    implicit none
    real(8) :: value
    if(value<0d0) print '(a)', 'Negative first value.'
end
