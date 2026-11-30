module m
  implicit none
  type :: results
     integer, allocatable :: idx(:)
     real(8), allocatable :: coeff(:)
     real(8) :: sse
  end type
contains
  subroutine calculate(a,b,c,op)
    integer, allocatable, intent(inout) :: a(:)
    real(8), allocatable, optional, intent(out) :: b(:)
    real(8), optional, intent(out) :: c
    integer, intent(in) :: op
    if (op == 1) then
      if (.not. allocated(a)) allocate(a(-1:0))
      a(-1)=10
      a(0)=20
      if (present(b)) then
        allocate(b(2:3))
        b(2)=1.5d0
        b(3)=2.5d0
      end if
      if (present(c)) c=4d0
    else
      if (allocated(a)) deallocate(a)
    end if
  end subroutine
  subroutine relay(r,op)
    type(results), intent(inout) :: r
    integer, intent(in) :: op
    call calculate(r%idx,r%coeff,r%sse,op)
  end subroutine
end module
program main
  use m
  implicit none
  type(results) :: r
  call relay(r,1)
  write(*,'(4i4)') lbound(r%idx,1),ubound(r%idx,1),r%idx
  write(*,'(2i4,3f8.2)') lbound(r%coeff,1),ubound(r%coeff,1),r%coeff,r%sse
  call relay(r,2)
  write(*,'(2l2)') allocated(r%idx),allocated(r%coeff)
end program
