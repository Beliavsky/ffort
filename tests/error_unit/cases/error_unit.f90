program split_output
    use, intrinsic :: iso_fortran_env, only: error_unit, out_stream => output_unit
    implicit none
    write(out_stream, '(a)', advance='no') 'out: '
    write(error_unit, '(a)', advance='no') 'err: '
    write(out_stream, '(i0)') 4
    write(error_unit, '(i0)') 5
    write(unit=error_unit, fmt='(a)') 'another error'
end program split_output
