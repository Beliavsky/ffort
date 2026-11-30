module environment
    implicit none
    real :: shift
end module

program witness
    use environment
    implicit none
    integer :: before, after
    real :: scale
    read(*,*,end=900) before, shift, scale, after
    print '(i4,2f8.2,i4)', before, shift, scale, after
900 continue
    print '(a)', 'completed'
end program
