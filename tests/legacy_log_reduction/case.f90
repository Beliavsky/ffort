subroutine aggregate(n, values, mean)
    implicit none
    integer :: n
    real(8) :: values(n)
    real(8) :: mean
    mean = exp(sum(log(values(1:n)))/real(n,kind=8))
end
program verify
    implicit none
    real(8) :: values(4), mean
    values=[1d0,4d0,16d0,81d0]
    call aggregate(3,values,mean)
    write (*,'(f14.8)') mean
    call aggregate(1,values,mean)
    write (*,'(f14.8)') mean
end program
