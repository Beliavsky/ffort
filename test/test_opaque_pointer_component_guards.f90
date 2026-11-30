program opaque_pointer_component_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character, parameter :: lf=achar(10)
    character(*), parameter :: src='module opaque_mod'//lf// &
        'type :: opaque_type'//lf// &
        'real, dimension(:), pointer :: v'//lf// &
        'end type'//lf// &
        'end module'//lf// &
        'program demo'//lf// &
        'integer :: holder'//lf// &
        'holder=1'//lf// &
        'end program'//lf
    type(program_t) :: parsed,bad
    type(diagnostic_t) :: d

    call parse_subset(src,parsed,d)
    if(d%code/=0) then
        print *, d%message
        error stop 1
    end if
    call verify_frontend(src,parsed,d)
    if(d%code/=0) then
        print *, d%message
        error stop 2
    end if
    if(.not.parsed%derived_types(1)%component_pointer(1))error stop 3
    if(parsed%derived_types(1)%component_allocatable(1))error stop 4

    bad=parsed
    bad%derived_types(1)%component_pointer(1)=.false.
    bad%derived_types(1)%component_allocatable(1)=.true.
    call verify_frontend(src,bad,d)
    if(d%code==0.or.index(d%message,'POINTER differs')==0)error stop 5
    d=diagnostic_t()

    bad=parsed
    bad%symbols(1)%typ=ty_derived_base+1
    call execute_program(bad,d,100_int64)
    if(d%code==0.or.index(d%message,'declaration-only')==0)error stop 6
    d=diagnostic_t()

    bad=parsed
    bad%expressions(1)%typ=ty_derived_base+1
    call execute_program(bad,d,100_int64)
    if(d%code==0.or.index(d%message,'declaration-only')==0)error stop 7
    d=diagnostic_t()

    bad=parsed
    bad%derived_types(1)%component_allocatable(1)=.true.
    call execute_program(bad,d,100_int64)
    if(d%code==0.or.index(d%message,'declaration-only')==0)error stop 8
end program opaque_pointer_component_guards
