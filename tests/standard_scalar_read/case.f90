program scalar_input
    use, intrinsic :: iso_fortran_env, only : int64, real64
    implicit none
    integer :: i, j, k, ios
    integer(int64) :: big
    real(real64) :: weight
    complex(real64) :: z
    logical :: flag
    character(12) :: title
    read(*,*,iostat=ios) i, big, weight, z, flag, title
    if (ios /= 0) stop 1
    print '(i0,1x,i0,3(1x,f5.1),1x,l1,1x,a)', i, big, weight, real(z,real64), aimag(z), flag, trim(title)
    i=55; j=66; k=77
    read(*,*,iostat=ios) i, j, k
    if (ios /= 0) stop 2
    print '(i0,1x,i0,1x,i0)', i, j, k
    read(*,*,iostat=ios) i, j, k
    if (ios >= 0) stop 3
    print '(a)', 'end of input'
end program
