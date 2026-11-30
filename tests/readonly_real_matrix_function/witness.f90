module chart_functions
    implicit none
    interface
        function count_below(grid,point)
            real, intent(in) :: grid(:),point
            integer :: count_below
        end function
        function row_score(grid,first,second,point)
            real, intent(in) :: grid(:),first(:),second(:),point
            real :: row_score
        end function
        function surface_score(ys,xs,first,second,y,x)
            real, intent(in) :: ys(:),xs(:),first(:,:),second(:,:),y,x
            real :: surface_score
        end function
    end interface
end module

function count_below(grid,point)
    implicit none
    real, intent(in) :: grid(:),point
    integer :: count_below,i
    i=1
    count_below=0
    do
        if(i>size(grid)) exit
        if(grid(i)<point) count_below=count_below+1
        i=i+1
    end do
end function

function row_score(grid,first,second,point)
    use chart_functions, only: count_below
    implicit none
    real, intent(in) :: grid(:),first(:),second(:),point
    real :: row_score
    integer :: i
    i=max(min(count_below(grid,point),size(grid)),1)
    row_score=first(i)+10.0*second(i)
end function

function surface_score(ys,xs,first,second,y,x)
    use chart_functions, only: row_score
    implicit none
    real, intent(in) :: ys(:),xs(:),first(:,:),second(:,:),y,x
    real :: surface_score
    real :: scores(size(ys))
    integer :: j
    do j=1,size(ys)
        scores(j)=row_score(xs,first(j,:),second(j,:),x)
    end do
    surface_score=scores(1)+y*scores(2)
end function

program test_chart
    use chart_functions, only: surface_score
    implicit none
    real :: ys(2),xs(3),aa(2,3),bb(2,3),f
    ys=[1.0,2.0]
    xs=[0.0,2.0,4.0]
    aa(1,:)=[1.0,2.0,3.0]
    aa(2,:)=[4.0,5.0,6.0]
    bb(1,:)=[7.0,8.0,9.0]
    bb(2,:)=[10.0,11.0,12.0]
    f=surface_score(ys,xs,aa,bb,2.0,3.0)
    print '(3f8.1)',f,aa(2,2),bb(1,2)
end program
