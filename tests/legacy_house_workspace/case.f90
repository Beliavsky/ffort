program house_workspace
    implicit none
    integer :: n, row, col
    real(8) :: a(4,4), b(4,4), h(4,4), v(4), tmp(6)
    n=4
    row=2
    col=2
    a=0d0
    a(2,:)=[9d0,3d0,4d0,0d0]
    call row_transform(n,a,row,col,h)
    b=matmul(a,h)
    print *, b(2,:), a(2,:)
    v=[77d0,3d0,4d0,0d0]
    tmp=-7d0
    call normalize_work(n,v,col,tmp)
    print *, tmp
    call normalize_work(n,v,0,tmp)
    print *, tmp
    v=0d0
    call normalize_work(n,v,col,tmp)
    print *, tmp
end program

subroutine row_transform(n,a,row,col,h)
    implicit none
    integer :: n,row,col
    real(8) :: a(n,n),h(n,n)
    real(8) :: from_row(n), unit(n)
    from_row(1:col-1)=0d0
    from_row(col:n)=a(row,col:n)
    call normalize_work(n,from_row,col,unit)
    call build_reflection(n,unit,h)
end subroutine

subroutine normalize_work(n,x,k,vecout)
    implicit none
    integer :: n,k
    real(8) :: x(n),vecout(n), radius
    vecout(1:n)=0d0
    if(k<1.or.k>=n) return
    radius=sqrt(dot_product(x(k:n),x(k:n)))
    if(radius==0d0) return
    vecout(k)=sign(radius,x(k))+x(k)
    vecout(k+1:n)=x(k+1:n)
    radius=sqrt(dot_product(vecout(k:n),vecout(k:n)))
    vecout(k:n)=vecout(k:n)/radius
end subroutine

subroutine build_reflection(n,v,h)
    implicit none
    integer :: n,i,j
    real(8) :: v(n),h(n,n), mag2
    mag2=sum(v(1:n)**2)
    call place_eye(n,h)
    do j=1,n
        do i=1,n
            h(i,j)=h(i,j)-2d0*v(i)*v(j)/mag2
        end do
    end do
end subroutine

subroutine place_eye(n,h)
    implicit none
    integer :: n,i
    real(8) :: h(n,n)
    h(1:n,1:n)=0d0
    do i=1,n
        h(i,i)=1d0
    end do
end subroutine
