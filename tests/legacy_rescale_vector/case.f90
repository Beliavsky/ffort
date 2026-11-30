subroutine normalize(n,values)
    implicit none
    integer :: n
    real(8) :: values(n)
    real(8) :: lo,hi
    lo=minval(values(1:n))
    hi=maxval(values(1:n))
    if(lo==hi) then
        values(1:n)=0.5d0
    else
        values(1:n)=(values(1:n)-lo)/(hi-lo)
    end if
end
subroutine map_range(n,values,lower,upper,result)
    implicit none
    integer :: n
    real(8) :: values(n),lower,upper,result(n)
    real(8) :: lo,hi
    if(lower==upper) then
        result(1:n)=lower
        return
    end if
    lo=minval(values(1:n))
    hi=maxval(values(1:n))
    if(lo==hi) then
        result(1:n)=(lower+upper)*0.5d0
    else
        result(1:n)=lower+(upper-lower)*(values(1:n)-lo)/(hi-lo)
    end if
end
program verify
    implicit none
    real(8) :: x(4),y(4)
    x=[3d0,1d0,7d0,42d0]
    y=-99
    call map_range(3,x,-2d0,4d0,y)
    write(*,'(4f7.2)') x,y
    call normalize(3,x)
    write(*,'(4f7.2)') x
    call map_range(3,x,-2d0,-2d0,y)
    write(*,'(4f7.2)') y
    x(1:3)=8d0
    call map_range(3,x,-2d0,4d0,y)
    write(*,'(4f7.2)') y
    call normalize(3,x)
    write(*,'(4f7.2)') x
    call normalize(0,x)
    call map_range(0,x,-2d0,4d0,y)
    write(*,'(4f7.2)') x,y
end program
