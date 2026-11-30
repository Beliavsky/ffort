program check_edges
    implicit none
    real(kind=8) :: a(3),b(5)
    a=[11d0,17d0,29d0]
    b=-1d0
    call set_edges(3,a,b)
    print *,int(b)
end program
subroutine set_edges(n,a,b)
    implicit none
    integer :: n
    real(kind=8) :: a(n),b(0:n)
    b(0)=a(1)
    b(n)=a(n)
end subroutine
