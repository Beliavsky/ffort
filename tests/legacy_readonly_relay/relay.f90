module relay_examples
  implicit none
contains
  subroutine solve(n,b,answer)
    integer,intent(in) :: n
    real(8),intent(in) :: b(n)
    real(8),intent(out) :: answer
    call factor_then_solve(n,b,answer)
  end subroutine

  subroutine factor_then_solve(n,b,answer)
    integer :: n
    real(8) :: b(n)
    real(8),intent(out) :: answer
    call apply_factor(n,b,answer)
  end subroutine

  subroutine apply_factor(n,y,answer)
    integer :: n
    real(8) :: y(n)
    real(8),intent(out) :: answer
    integer :: i
    answer=0d0
    do i=1,n
      answer=answer+i*y(i)
    end do
  end subroutine

  subroutine change(v)
    real(8),intent(inout) :: v
    v=42d0
  end subroutine
end module

program check_relay
  use relay_examples
  implicit none
  real(8) :: b(3),answer
  b=[2d0,3d0,4d0]
  call solve(3,b,answer)
  print *,answer,b
end program
