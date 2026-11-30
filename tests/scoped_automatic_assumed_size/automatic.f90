module automatic_association
  implicit none
contains
  subroutine run(n,m,result_value)
    integer,intent(in) :: n,m
    real(8),intent(out) :: result_value
    real(8) :: work(max(n+1,m))
    work=-91d0
    call fill(n,work)
    result_value=sum(work)
  end subroutine

  subroutine fill(n,x)
    integer,intent(in) :: n
    real(8),intent(inout) :: x(*)
    integer :: i
    do i=1,n
      x(i)=2d0*i
    end do
  end subroutine
end module
program verify_auto
  use automatic_association
  implicit none
  real(8) :: answer
  call run(3,4,answer)
  print *,answer
  call run(2,5,answer)
  print *,answer
end program
