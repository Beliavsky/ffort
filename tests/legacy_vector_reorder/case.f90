subroutine gather_prefix(length, values, order)
implicit none
integer :: length
integer :: order(length)
real(8) :: values(length)
real(8) :: scratch(length)
scratch(1:length) = values(order(1:length))
values(1:length) = scratch(1:length)
return
end

program verify
implicit none
real(8) :: x(6)
integer :: idx(6)
x=[10d0,20d0,30d0,40d0,41d0,42d0]
idx=[3,1,3,2,55,56]
call gather_prefix(4,x,idx)
write(*,'(6f8.2)') x
call gather_prefix(0,x,idx)
write(*,'(6f8.2)') x
write(*,'(6i8)') idx
end program verify
