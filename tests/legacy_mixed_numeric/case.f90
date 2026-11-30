program check_weighted_sum
    implicit none
    real(8), external :: weighted
    real(8) :: x(4)
    integer :: counts(3)
    integer(8) :: offsets(3)
    x=[1.5d0,3d0,0.5d0,99d0]
    counts=[2,-1,4]
    offsets=[4_8,0_8,-2_8]
    print *,int(weighted(3,x,counts,offsets))
end program
function weighted(n,x,counts,offsets)
    implicit none
    integer :: n
    integer :: counts(n)
    integer(8) :: offsets(n)
    real(8) :: x(n),weighted
    weighted=dot_product(x,real(counts,kind=8))+sum(real(offsets,kind=8))
end function
