program independent_cursors
    use, intrinsic :: iso_fortran_env, only: error_unit, output_unit
    implicit none
    write(output_unit, '(a,tl2)', advance='no') 'abcd'
    write(error_unit, '(a,tl1)', advance='no') 'efgh'
    write(output_unit, '(a)') 'B'
    write(error_unit, '(a)') 'R'
end program independent_cursors
