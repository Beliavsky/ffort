module scalar_objective_api
    implicit none
    interface
        function score(func, x, err)
            real, intent(in) :: x
            real, intent(out) :: err
            real :: score
            interface
                function func(p)
                    real, intent(in) :: p
                    real :: func
                end function
            end interface
        end function
    end interface
end module
function score(func, x, err)
    implicit none
    real, intent(in) :: x
    real, intent(out) :: err
    real :: score, sample(2,2)
    interface
        function func(p)
            real, intent(in) :: p
            real :: func
        end function
    end interface
    sample(1,2) = (func(x+1.)-func(x))/2.
    score = sample(1,2)
    err = func(x+0.5)-func(x-0.5)
end function
program measure
    use scalar_objective_api, only: score
    implicit none
    interface
        function power2(p)
            real, intent(in) :: p
            real :: power2
        end function
        function affine(p)
            real, intent(in) :: p
            real :: affine
        end function
    end interface
    real :: result, err
    result = score(power2, 2., err)
    print '(2f7.2)', result, err
    result = score(affine, 2., err)
    print '(2f7.2)', result, err
end program
function power2(p)
    implicit none
    real, intent(in) :: p
    real :: power2
    power2 = p*p
end function
function affine(p)
    implicit none
    real, intent(in) :: p
    real :: affine
    affine = 2.0*p+1.0
end function
