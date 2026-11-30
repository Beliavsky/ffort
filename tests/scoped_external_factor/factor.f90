subroutine factor(n,a,c,flag)
  implicit none
  integer, intent(in) :: n
  real(8), intent(in) :: a(n,n)
  real(8), intent(out) :: c(n,n)
  integer, intent(out) :: flag
  integer :: i,j
  real(8) :: v
  flag=0
  c=a
  do j=1,n
    c(1:j-1,j)=0d0
    do i=j,n
      v=a(j,i)-dot_product(c(j,1:j-1),c(i,1:j-1))
      if(i==j) then
        if(v<=0d0) then
          flag=1
          return
        end if
        c(j,j)=sqrt(v)
      else
        c(i,j)=v/c(j,j)
      end if
    end do
  end do
end subroutine
module factor_client
  implicit none
contains
  subroutine run_factor(n,a,l,info)
    integer, intent(in) :: n
    real(8), intent(in) :: a(n,n)
    real(8), intent(out) :: l(n,n)
    integer, intent(out) :: info
    real(8) :: work(n,n)
    integer :: flag
    call factor(n,a,work,flag)
    info=flag
    if (flag==0) l=work
  end subroutine
end module
program verify
  use factor_client
  implicit none
  real(8) :: a(2,2),original(2,2),l(2,2)
  integer :: flag
  a=reshape([4d0,2d0,2d0,3d0],[2,2])
  original=a
  call run_factor(2,a,l,flag)
  if(any(a/=original)) stop 2
  print *,flag,l
  a(2,2)=0.25d0
  call run_factor(2,a,l,flag)
  print *,flag
end program
