program named_error_unit
    use iso_fortran_env, only: log_unit => error_unit, output_unit
    implicit none
    character(3) :: fmt
    integer :: j
    fmt = '(a)'
    write(log_unit, fmt) 'alias'
    write(log_unit, '(3i1)') (j, j=1, 3)
    write(log_unit, *) 'list directed'
    write(output_unit, '(a)') 'ordinary'
end program named_error_unit
