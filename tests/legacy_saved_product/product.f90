program test
    implicit none
    real(8) :: a(2), b(3), weights(7), pairs(2,7)
    a = [2d0,3d0]
    b = [1d0,4d0,5d0]
    weights = -1d0
    pairs = -2d0

    call weight_step(1,2,a,2,6,weights)
    call point_step(1,2,a,2,6,pairs)
    call weight_step(2,3,b,2,6,weights)
    if(any(weights/=[2d0,3d0,8d0,12d0,10d0,15d0,-1d0])) stop 1
    print *,weights
    call point_step(2,3,b,2,6,pairs)
    if(any(pairs(1,:)/=[2d0,3d0,2d0,3d0,2d0,3d0,-2d0])) stop 2
    if(any(pairs(2,:)/=[1d0,1d0,4d0,4d0,5d0,5d0,-2d0])) stop 3
    print *,pairs

    call weight_step(1,3,b,2,6,weights)
    call weight_step(2,2,a,2,6,weights)
    if(any(weights/=[2d0,8d0,10d0,3d0,12d0,15d0,-1d0])) stop 4
    if(any(a/=[2d0,3d0]).or.any(b/=[1d0,4d0,5d0])) stop 5
    print *,weights
end program

subroutine weight_step(step,width,values,naxes,total,weights)
    implicit none
    integer :: step
    integer :: width
    integer :: naxes
    integer :: total
    real(8) :: values(width)
    real(8) :: weights(total)
    integer, save :: run, repetitions
    integer :: j,k,first
    call observe(naxes)
    if(step==1) then
        run=1
        repetitions=total
        weights(1:total)=1d0
    end if
    repetitions=repetitions/width
    do k=1,repetitions
        do j=1,width
            first=1+((k-1)*width+j-1)*run
            weights(first:first+run-1)=values(j)*weights(first:first+run-1)
        end do
    end do
    run=run*width
end

subroutine point_step(step,width,values,naxes,total,points)
    implicit none
    integer :: step
    integer :: width
    integer :: naxes
    integer :: total
    real(8) :: values(width)
    real(8) :: points(naxes,total)
    integer, save :: run, repetitions
    integer :: j,k,first
    if(step==1) then
        run=1
        repetitions=total
        points(1:naxes,1:total)=0d0
    end if
    repetitions=repetitions/width
    do k=1,repetitions
        do j=1,width
            first=1+((k-1)*width+j-1)*run
            points(step,first:first+run-1)=values(j)
        end do
    end do
    run=run*width
end

subroutine observe(n)
    implicit none
    integer :: n
    if(n<1) print '(a)', 'Invalid number of factors.'
end
