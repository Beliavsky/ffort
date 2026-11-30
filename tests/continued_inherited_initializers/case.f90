program witness
    implicit none
    integer, parameter :: n=3
    real(8), dimension(n) :: scratch, &
         a = (/ &
         1.0_8,2.0_8,3.0_8 /), &
         b = (/ &
         5.0_8,7.0_8,11.0_8 /)
    real(8) :: scalar=2.0_8, &
         c(n)=[13.0_8,17.0_8,19.0_8]
    scratch=a+b+c+scalar
    if (any(scratch/=[21.0_8,28.0_8,35.0_8])) error stop 1
    print '(3f6.1)',scratch
end program
