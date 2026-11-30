integer function nonnegative_residue(x,m)
    implicit none
    integer :: x,m
    nonnegative_residue=modulo(x,m)
end function
integer function circular_index(i,lower,upper)
    implicit none
    integer :: i,lower,upper,nonnegative_residue
    if (lower==upper) then
        circular_index=lower
    else
        circular_index=lower+nonnegative_residue(i-lower,upper-lower+1)
    end if
end function
subroutine rotate_prefix(n,k,a)
    implicit none
    integer :: n,k,i,j,circular_index
    real(8) :: a(n),scratch(n)
    do i=1,n
        j=circular_index(i+k,1,n)
        scratch(i)=a(j)
    end do
    a(1:n)=scratch(1:n)
end
program verify
    implicit none
    real(8) :: a(5)
    a=[1d0,2d0,3d0,4d0,99d0]
    call rotate_prefix(4,1,a)
    write(*,'(5f7.2)') a
    call rotate_prefix(4,-1,a)
    write(*,'(5f7.2)') a
    call rotate_prefix(4,10,a)
    write(*,'(5f7.2)') a
    call rotate_prefix(1,-7,a)
    call rotate_prefix(0,3,a)
    write(*,'(5f7.2)') a
end program
