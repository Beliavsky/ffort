module api
    implicit none
    interface fill
        subroutine fill_scalar(a)
            real,intent(out) :: a
        end subroutine
        subroutine fill_vector(a)
            real,intent(out) :: a(:)
        end subroutine
    end interface
end module
subroutine fill_scalar(a)
    implicit none
    real,intent(out) :: a
    a=3.5
end subroutine
subroutine fill_vector(a)
    implicit none
    real,intent(out) :: a(:)
    a=2.0
end subroutine
subroutine outer(result)
    use api, only: fill
    implicit none
    real,intent(out) :: result
    real :: sample
    call inner()
    result=sample
contains
    subroutine inner()
        real :: local
        call fill(local)
        call fill(sample)
        sample=local+sample
    end subroutine inner
end subroutine outer
program verify
    implicit none
    real :: observed
    call outer(observed)
    print '(f6.1)',observed
end program
