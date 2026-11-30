! SPDX-License-Identifier: MIT
program test_metadata
    use fi_ir
    use fi_parser, only : parse_subset
    use fi_frontend, only : verify_frontend
    use fi_runtime, only : execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'contains'//nl// &
        'integer function value(a)'//nl//'integer :: a(2,2)'//nl//'value=a(1,2)'//nl//'end function value'//nl// &
        'end module m'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl//'integer :: a(2,2)'//nl// &
        'a(1,2)=42'//nl//'if(value(a)/=42) error stop'//nl//'end program p'
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: mode, a, j
    do mode=0,4
        call parse_subset(source,p,d)
        if(d%code/=0) stop 1
        a=p%procedures(1)%args(1)
        j=p%procedures(1)%first
        if(.not.p%symbols(a)%readonly_explicit_function) stop 2
        select case(mode)
        case(1)
            p%symbols(a)%intentless_effect=3
        case(2)
            p%code(j)%symbol=a
        case(3)
            p%symbols(a)%is_target=.true.
        case(4)
            p%symbols(a)%intentless_vector=.false.
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(mode==0)) stop 3
        d=diagnostic_t()
        call execute_program(p,d)
        if((d%code==0).neqv.(mode==0)) stop 4
    end do
    print *, 'PASS: four readonly explicit-shape metadata mutations rejected'
end program test_metadata
