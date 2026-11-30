module bad_logging
    use, intrinsic :: iso_fortran_env, only: error_unit
    implicit none
contains
    pure subroutine bad_write()
        write(error_unit, '(a)') 'must-not-emit'
    end subroutine bad_write
end module bad_logging

program main
    use bad_logging, only: bad_write
    implicit none
    call bad_write()
end program main
