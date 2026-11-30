program virtual_and_error
    use, intrinsic :: iso_fortran_env, only: error_unit
    implicit none
    integer :: u
    u = 44
    open(unit=44, file='letters.txt', status='replace', action='write')
    write(error_unit, '(a)') 'stderr'
    write(u, '(a)') 'virtual'
    close(44)
    write(*, '(a)') 'stdout'
end program virtual_and_error
