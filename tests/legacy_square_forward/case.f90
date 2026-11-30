program test_square_forward
    implicit none
    integer :: n, row, col
    real(8) :: a(4,4), saved(4,4), g(4,4), ag(4,4), ga(4,4), padded(5,4)
    real(8) :: v(3), h(3,3)
    n=4
    row=4
    col=1
    a=reshape([4d0,10d0,14d0,3d0,7d0,11d0,15d0,19d0, &
               8d0,12d0,16d0,20d0,9d0,13d0,17d0,-4d0],[4,4])
    saved=a
    g=123d0
    call make_post(n,a,row,col,g)
    ag=matmul(a,g)
    print *,g,ag(4,1),ag(4,4)
    g=-123d0
    call make_pre(n,a,row,col,g)
    ga=matmul(g,a)
    print *,g,ga(4,1),ga(1,1)
    if(any(a/=saved).or.n/=4.or.row/=4.or.col/=1) stop 10
    padded=-6d0
    call seed_square(n,padded)
    print *,padded
    v=[1d0,2d0,2d0]
    h=-123d0
    call make_reflection(3,v,h)
    print *,h,v
end program

subroutine seed_square(n,g)
    implicit none
    integer :: n,i
    real(8) :: g(n,n)
    g(1:n,1:n)=0d0
    do i=1,n
        g(i,i)=1d0
    end do
end subroutine

subroutine make_post(n,a,row,col,g)
    implicit none
    integer :: n,row,col
    real(8) :: a(n,n),g(n,n)
    real(8) :: angle, c, s
    call seed_square(n,g)
    angle=atan2(a(row,col),a(row,row))
    c=cos(angle)
    s=sin(angle)
    g(row,row)=c
    g(col,col)=c
    g(row,col)=-s
    g(col,row)=s
end subroutine

subroutine make_pre(n,a,row,col,g)
    implicit none
    integer :: n,row,col
    real(8) :: a(n,n),g(n,n)
    real(8) :: angle
    call seed_square(n,g)
    angle=atan2(a(row,col),a(col,col))
    g(row,row)=cos(angle)
    g(col,col)=g(row,row)
    g(row,col)=-sin(angle)
    g(col,row)=-g(row,col)
end subroutine

subroutine make_reflection(n,v,h)
    implicit none
    integer :: n, i, j
    real(8) :: v(n), h(n,n), square_norm
    square_norm=sum(v(1:n)**2)
    call seed_square(n,h)
    do j=1,n
        do i=1,n
            h(i,j)=h(i,j)-2d0*v(i)*v(j)/square_norm
        end do
    end do
end subroutine
