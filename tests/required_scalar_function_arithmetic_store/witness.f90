module sampler_api
  implicit none
  interface
    function next_bit(seed)
      integer, intent(inout) :: seed
      integer :: next_bit
    end function
    function next_sample(seed)
      integer, intent(inout) :: seed
      real :: next_sample
    end function
  end interface
end module
function next_bit(seed)
  implicit none
  integer, intent(inout) :: seed
  integer :: next_bit
  seed=seed+1
  next_bit=mod(seed,2)
end function
function next_sample(seed)
  implicit none
  integer, intent(inout) :: seed
  real :: next_sample
  seed=seed+1
  next_sample=real(seed)*0.5
end function
program consumer
  use sampler_api, only: next_bit, next_sample
  implicit none
  real :: x(2)
  integer :: seed,i,k
  x=2.0
  seed=0
  do i=1,2
    x(i)=x(i)*(1.0+0.2*next_sample(seed))
  end do
  seed=0
  k=0
  do i=1,3
    k=k+next_bit(seed)*(2**i)
  end do
  print '(2(f6.3,1x),2(i0,1x))',x,k,seed
end program
