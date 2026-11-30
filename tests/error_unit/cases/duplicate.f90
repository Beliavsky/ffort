program same_scope
    use iso_fortran_env, only: error_unit
    use iso_fortran_env, only: error_unit
    implicit none
    write(error_unit, '(a)') 'must-not-emit'
end program same_scope
