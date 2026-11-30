program example
implicit none
real(8) :: empty_rows(0,3),empty_cols(3,0), empty_results(3)
real(8) :: b(3,3), bcols(3), brows(3)
real(8) :: a(3,2), x(3,2), rows(3), cols(2)
a=reshape([1d0,3d0,5d0,9d0,9d0,9d0],[3,2])
call columns(3,2,a,cols)
if(any(abs(cols-[2d0,0d0])>1d-12)) stop 1
call rows_std(3,2,a,rows)
if(any(abs(rows-[8d0,6d0,4d0]/sqrt(2d0))>1d-12)) stop 2
call normalize(3,2,a,x)
if(any(abs(x-reshape([-1d0,0d0,1d0,0d0,0d0,0d0],[3,2]))>1d-12)) stop 3
if(any(a/=reshape([1d0,3d0,5d0,9d0,9d0,9d0],[3,2]))) stop 4
print *,cols,rows,x

empty_results = -99d0
call columns(0,3,empty_rows,empty_results)
if(any(empty_results/=0d0)) stop 5
empty_results = -99d0
call rows_std(3,0,empty_cols,empty_results)
if(any(empty_results/=0d0)) stop 6
empty_results = -99d0
call columns(3,0,empty_cols,empty_results)
if(any(empty_results/=-99d0)) stop 7
call rows_std(0,3,empty_rows,empty_results)
if(any(empty_results/=-99d0)) stop 8
b = reshape([1d0,2d0,3d0,3d0,4d0,6d0,5d0,6d0,9d0],[3,3])
call columns(3,3,b,bcols)
call rows_std(3,3,b,brows)
if(any(abs(bcols-[1d0,sqrt(7d0/3d0),sqrt(13d0/3d0)])>1d-12)) stop 9
if(any(abs(brows-[2d0,2d0,3d0])>1d-12)) stop 10
print *, 'statistics passed'
end program
subroutine normalize ( m, n, x, xs )
  implicit none
  integer :: m
  integer :: n
  integer :: j
  real(kind=8) :: mu(n)
  real(kind=8) :: sigma(n)
  real(kind=8) :: x(m,n)
  real(kind=8) :: xs(m,n)
  call means_of_columns ( m, n, x, mu )
  call columns ( m, n, x, sigma )
  do j = 1, n
    if (sigma(j) /= 0.0D+00 ) then
      xs(1:m,j) = ( x(1:m,j) - mu(j) ) / sigma(j)
    else
      xs(1:m,j) = 0.0D+00
    end if
  end do
  return
end
subroutine columns ( m, n, a, stds )
  implicit none
  integer :: m
  integer :: n
  real(kind=8) :: a(m,n)
  integer :: j
  real(kind=8) :: stds(n)
  do j = 1, n
    call sample_sd ( m, a(1:m,j), stds(j) )
  end do
  return
end
subroutine rows_std ( m, n, a, stds )
  implicit none
  integer :: m
  integer :: n
  real(kind=8) :: a(m,n)
  integer :: i
  real(kind=8) :: stds(m)
  do i = 1, m
    call sample_sd ( n, a(i,1:n), stds(i) )
  end do
  return
end
subroutine means_of_columns ( m, n, a, means )
  implicit none
  integer :: m
  integer :: n
  real(kind=8) :: a(m,n)
  integer :: j
  real(kind=8) :: means(n)
  do j = 1, n
    means(j) = sum ( a(1:m,j) ) / real ( m, kind = 8 )
  end do
  return
end
subroutine sample_sd ( n, a, std )
  implicit none
  integer :: n
  real(kind=8) :: a(n)
  real(kind=8) :: mean
  real(kind=8) :: std
  if (n < 2 ) then
    std = 0.0D+00
  else
    mean = sum ( a(1:n) ) / real ( n, kind = 8 )
    std = sum ( ( a(1:n) - mean ) ** 2 )
    std = sqrt ( std / real ( n - 1, kind = 8 ) )
  end if
  return
end
