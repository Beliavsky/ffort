module m_relay
    implicit none
contains
    subroutine leaf(ld,a,x)
        integer :: ld
        real(8) :: a(ld,*)
        real(8) :: x(*)
        a(2,2)=a(2,2)+x(2)
    end subroutine

    subroutine relay(ld,n,a,x)
        integer :: ld,n
        real(8) :: a(ld,n)
        real(8) :: x(n)
        call leaf(ld,a,x)
    end subroutine
end module
program check_relay
    use m_relay
    implicit none
    real(8) :: a(4,3), x(3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0,7d0,8d0,9d0,10d0,11d0,12d0],[4,3])
    x=[31d0,32d0,33d0]
    call relay(4,3,a,x)
    if(any(a(:,1)/=[1d0,2d0,3d0,4d0])) stop 1
    if(any(a(:,2)/=[5d0,38d0,7d0,8d0])) stop 2
    if(any(a(:,3)/=[9d0,10d0,11d0,12d0])) stop 3
    if(any(x/=[31d0,32d0,33d0])) stop 4
    print *,a,x
end program
