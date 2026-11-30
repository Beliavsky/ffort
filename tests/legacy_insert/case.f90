program insertion_check
    implicit none
    real(8) :: a(5)
    a(1:3)=[10d0,20d0,30d0]
    a(5)=-99d0
    call insert_value(3,a,2,15d0)
    print *,int(a)
    call insert_value(0,a,1,5d0)
    print *,int(a(1:2))
    call insert_value(3,a,4,35d0)
    print *, int(a(4:5))
end program
subroutine insert_value(n,a,pos,value)
    implicit none
    integer :: n,pos,i
    real(8) :: a(n+1),value
    if(pos<1.or.pos>n+1)then
        write(*,'(a,i0)') 'Invalid position: ',pos
        stop 1
    end if
    do i=n+1,pos+1,-1
        a(i)=a(i-1)
    end do
    a(pos)=value
end subroutine
