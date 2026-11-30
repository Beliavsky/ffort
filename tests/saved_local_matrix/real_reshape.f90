program example
    implicit none
    call bump()
    call bump()
end program
subroutine bump()
    implicit none
    real(8) :: a(2,2)=reshape([1d0,2d0,3d0,4d0],[2,2])
    a(1,1)=a(1,1)+1d0
    print *,int(a(1,1)),int(a(2,2))
end subroutine
