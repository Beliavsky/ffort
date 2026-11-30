subroutine sign_step(n,value,finished)
    implicit none
    integer :: n
    real(8) :: value(n)
    logical :: finished
    integer :: i,last
    last=0
    do i=1,n
        if (value(i)>0d0) then
            last=i
            exit
        end if
    end do
    finished=last==0
    if (finished) last=n
    value(1:last)=-value(1:last)
end
subroutine shift_box(n,lower,upper,value,finished)
    implicit none
    integer :: n
    real(8) :: lower(n),upper(n),value(n)
    logical :: finished
    integer :: i
    if (finished) then
        value(1:n)=2d0*lower(1:n)-value(1:n)
        finished=.false.
    else
        i=n
        do while (i>=1)
            if (value(i)<upper(i)) then
                value(i)=2d0*upper(i)-value(i)
                return
            end if
            i=i-1
        end do
        finished=.true.
    end if
end
program verify
    implicit none
    real(8) :: x(3),lo(2),hi(2)
    logical :: done
    integer :: i
    x=[2d0,3d0,77d0]
    do i=1,4
        call sign_step(2,x,done)
        write(*,'(3f8.1,1x,l1)') x,done
    end do
    call sign_step(0,x,done)
    write(*,'(3f8.1,1x,l1)') x,done
    lo=[0d0,1d0]
    hi=[2d0,4d0]
    x=[1d0,2d0,77d0]
    done=.true.
    do i=1,4
        call shift_box(2,lo,hi,x,done)
        write(*,'(3f8.1,1x,l1)') x,done
    end do
    write(*,'(4f8.1)') lo,hi
end program
