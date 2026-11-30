module logging
    use, intrinsic :: iso_fortran_env, only: error_unit
    implicit none
    private
    public :: write_host, write_local
contains
    subroutine write_host()
        write(error_unit, '(a)') 'host import'
    end subroutine write_host
    subroutine write_local()
        use, intrinsic :: iso_fortran_env, only: error_unit
        write(error_unit, '(a)') 'local import'
    end subroutine write_local
end module logging

program test_logging
    use logging, only: write_host, write_local
    implicit none
    call write_host()
    call write_local()
end program test_logging
