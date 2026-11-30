program t
    implicit none
    integer :: k
    real(8) :: a(6), prob(6)
    a=[-1001d0,-1000d0,-1000d0,-1003d0,99d0,99d0]
    prob=-51d0
    call last_peak(0,a,k)
    if(k/=0) stop 1
    call last_peak(4,a,k)
    if(k/=3) stop 2
    print *,k
    call normalize(4,a,prob)
    if(any(prob(5:)/=-51d0)) stop 3
    if(prob(2)/=prob(3).or.prob(4)>=prob(2)) stop 4
    if(abs(sum(prob(1:4))-1d0)>1d-14) stop 5
    print *,a,prob
    call normalize(1,a,prob)
    if(prob(1)/=1d0.or.prob(6)/=-51d0) stop 6
    print *,prob
end program

subroutine normalize(n,x,p)
    implicit none
    integer :: n
    real(8) :: x(n),p(n)
    integer :: peak
    real(8) :: total
    call last_peak(n,x,peak)
    total=sum(exp(x(1:n)-x(peak)))
    p(1:n)=exp(x(1:n)-x(peak))/total
end subroutine

subroutine last_peak(n,v,k)
    implicit none
    integer :: n,k,i
    real(8) :: v(n)
    k=0
    if(n>0) then
        k=1
        do i=2,n
            if(v(i)>=v(k)) k=i
        end do
    end if
end subroutine
