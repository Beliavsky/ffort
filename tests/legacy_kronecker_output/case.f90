program verify_product
    implicit none
    integer :: lm, ln, rm, rn
    real(8) :: left(2,1), right(1,2), output(2,2)
    lm=2
    ln=1
    rm=1
    rn=2
    left(1,1)=1.0d0
    left(2,1)=2.0d0
    right(1,1)=3.0d0
    right(1,2)=5.0d0
    call kron(lm,ln,left,rm,rn,right,output)
    print '(i0,3(1x,i0))', int(output(1,1)), int(output(2,1)), int(output(1,2)), int(output(2,2))
end program

subroutine kron(lm,ln,a,rm,rn,b,c)
    implicit none
    integer :: lm, ln, rm, rn
    real(8) :: a(lm,ln), b(rm,rn), c(lm*rm,ln*rn)
    integer :: i,j,i0,j0,i1,j1,i2,j2
    do j1=1,ln
        do i1=1,lm
            i0=(i1-1)*rm
            j0=(j1-1)*rn
            j=j0
            do j2=1,rn
                j=j+1
                i=i0
                do i2=1,rm
                    i=i+1
                    c(i,j)=a(i1,j1)*b(i2,j2)
                end do
            end do
        end do
    end do
    return
end subroutine
