module sweep_witness_mod
implicit none
integer, parameter :: dp=kind(0d0)
type :: subset_reg_results
   integer, allocatable :: ivar(:)
   real(kind=dp), allocatable :: coeff(:)
   real(kind=dp) :: sse
end type
contains
subroutine sweep_reg_add_var(asweep,res,k_added)
real(kind=dp), intent(inout) :: asweep(:,:)
type(subset_reg_results), intent(inout) :: res
integer, intent(out), optional :: k_added
   if (allocated(res%ivar)) deallocate(res%ivar)
   allocate(res%ivar(2))
   res%ivar=[2,4]
   res%coeff(1)=res%coeff(1)+1.0_dp
   res%sse=res%sse+2.0_dp
   asweep(1,1)=asweep(1,1)+1.0_dp
   if (present(k_added)) k_added=int(asweep(1,1))
end subroutine
subroutine sweep_forward_reg(asweep,res,k_added)
! successively add the variables to the regression that improve the fit the most, based on minimizing the sum of squared errors (sse)
real(kind=dp)           , intent(in out)   :: asweep(:,:) ! (m,m) -- sweep matrix -- last row and column correspond to response
type(subset_reg_results), intent(in out)   :: res(:)      ! (nfwd+1) stores sequence of regression results
integer                 , intent(out)      :: k_added(:)  ! (nfwd)   variables added to regression     
integer                                    :: ifwd,nfwd,j
nfwd = size(k_added)
if (size(res) /= nfwd+1) then
   write (*,*) "in sweep_forward_reg, size(res), size(k_added) =",size(res),size(k_added), &
               "need size(res) == size(k_added) + 1, STOPPING"
   stop
end if
do ifwd=1,nfwd
   j = ifwd + 1
   res(j) = res(ifwd)
   call sweep_reg_add_var(asweep,res(j),k_added(ifwd)) ! in out: asweep,res(j) ; out: k_added(ifwd)
!   print*,"ifwd, k_added(ifwd) =",ifwd,k_added(ifwd) !! debug
!   call display(res(j))
end do
end subroutine sweep_forward_reg
end module
program main
use sweep_witness_mod
implicit none
type(subset_reg_results),allocatable :: res(:)
type(subset_reg_results) :: initial
real(kind=dp) :: asweep(1,1)
integer :: k_added(2)
allocate(res(3))
allocate(initial%ivar(1),initial%coeff(1))
initial%ivar(1)=12
initial%coeff(1)=0.25_dp
initial%sse=5.0_dp
res(1)=initial
asweep(1,1)=3.0_dp
call sweep_forward_reg(asweep,res,k_added)
write(*,'(2i4)') k_added
write(*,'(f8.2)') asweep(1,1)
write(*,'(i4,2f8.2)') res(1)%ivar(1), res(1)%coeff(1), res(1)%sse
write(*,'(2i4,2f8.2)') res(2)%ivar(1), res(2)%ivar(2), res(2)%coeff(1), res(2)%sse
write(*,'(2i4,2f8.2)') res(3)%ivar(1), res(3)%ivar(2), res(3)%coeff(1), res(3)%sse
end program
