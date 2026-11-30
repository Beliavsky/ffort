program untrusted_number
    use, intrinsic :: iso_fortran_env, only: error_unit
    implicit none
    integer :: u
    u = error_unit
    write(u, '(a)') 'must-not-emit'
end program untrusted_number
