module scalar_objective_api
    implicit none
    interface
        function score(objective, x, err)
            real, intent(in) :: x
            real, intent(out) :: err
            real :: score
            interface
                function objective(p)
                    real, intent(in) :: p
                    real :: objective
                end function
            end interface
        end function
    end interface
end module
function score(func, x, err)
    implicit none
    real, intent(in) :: x
    real, intent(out) :: err
    real :: score
    interface
        function func(p)
            real, intent(in) :: p
            real :: func
        end function
    end interface
    score = func(x+1.)
    err = func(x)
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
    result = score(err=err, x=2., objective=power2)
    print '(2f7.2)', result, err
    result = score(objective=affine, err=err, x=2.)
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
