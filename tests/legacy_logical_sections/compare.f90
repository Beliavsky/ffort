program p
    implicit none
    logical, external :: greater
    real(8) :: a(-1:2,4:6), key(0:2)
    logical :: nested
    a=reshape([9d0,1d0,4d0,-1d0,9d0,1d0,2d0,8d0,9d0,1d0,3d0,9d0],[4,3])
    key=[1d0,3d0,9d0]
    print *, greater(3,a(0:2,4),key(:)), greater(3,a(0:2,5),key(:)), greater(3,a(0:2,6),key(:))
    print *, greater(3,a(2:0:-1,4),key(2:0:-1))
    print *, greater(0,a(1:0,4),key(1:0))
    call nested_compare(nested)
    print *,nested
end program

subroutine nested_compare(yes)
    implicit none
    logical, intent(out) :: yes
    logical :: greater
    real(8) :: a(3,2),key(3)
    a=reshape([1d0,4d0,-1d0,1d0,2d0,8d0],[3,2])
    key=[1d0,3d0,9d0]
    yes=greater(3,a(:,1),key(:))
end subroutine

logical function greater(n,a,b)
    implicit none
    integer :: n
    real(8) :: a(n),b(n)
    integer :: i
    greater=.false.
    do i=1,n
        if (b(i)<a(i)) then
            greater=.true.
            exit
        else if(a(i)<b(i)) then
            exit
        end if
    end do
end function
