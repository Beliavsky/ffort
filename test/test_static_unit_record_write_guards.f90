! SPDX-License-Identifier: MIT
program test_static_unit_record_write_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module selected_m'//nl// &
        '  use, intrinsic :: iso_fortran_env, only: output_unit'//nl// &
        '  implicit none'//nl// &
        '  type :: civil'//nl// &
        '    integer :: month,day,year'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine show(x,i,unit)'//nl// &
        '    type(civil),intent(in) :: x(-1:)'//nl// &
        '    integer,intent(in) :: i'//nl// &
        '    integer,intent(in),optional :: unit'//nl// &
        '    integer :: u'//nl// &
        '    if (present(unit)) then'//nl// &
        '      u=unit'//nl// &
        '    else'//nl// &
        '      u=output_unit'//nl// &
        '    end if'//nl// &
        '    write (u,"(2(i2.2,''/''),i4.4)") x(i)'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use selected_m,only:civil,show'//nl// &
        '  implicit none'//nl// &
        '  type(civil),allocatable :: a(:)'//nl// &
        '  integer :: u'//nl// &
        '  allocate(a(7:8))'//nl// &
        '  a(7)%month=2'//nl// &
        '  a(7)%day=29'//nl// &
        '  a(7)%year=2000'//nl// &
        '  a(8)%month=11'//nl// &
        '  a(8)%day=23'//nl// &
        '  a(8)%year=2026'//nl// &
        '  call show(a,-1)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,j,checks,a,b
    j=0;checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do r=1,good%nc
        if(good%code(r)%a==0)cycle
        if(.not.has_static_formatted_record_items(good,good%code(r)))cycle
        exit
    end do
    call expect(r<=good%nc)
    a=good%code(r)%a;b=good%code(r)%items(1)
    do j=1,6
        bad=good
        select case(j)
        case(1);bad%symbols(bad%expressions(a)%symbol)%is_saved=.true.
        case(2);bad%code(r)%c=a
        case(3);bad%code(r)%advance_mode=1
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%expressions(b)%parenthesized=.true.
        case(6);bad%code(r)%items=[b,b]
        end select
        if(j/=4)call expect(.not.has_static_formatted_record_items(bad,bad%code(r)))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: bare unit formatted record assertions: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,checks
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
