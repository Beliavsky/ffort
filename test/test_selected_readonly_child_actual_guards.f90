! SPDX-License-Identifier: MIT
program test_selected_readonly_child_actual_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module clock_strings'//nl// &
        '  implicit none'//nl// &
        '  type :: reading'//nl// &
        '    integer :: hour'//nl// &
        '    integer :: minute'//nl// &
        '  end type'//nl// &
        '  type :: date_mark'//nl// &
        '    integer :: number'//nl// &
        '  end type'//nl// &
        '  type :: stamp'//nl// &
        '    type(date_mark) :: date'//nl// &
        '    type(reading) :: clock'//nl// &
        '    type(reading) :: other'//nl// &
        '  end type'//nl// &
        '  interface str'//nl// &
        '    module procedure str_clock,str_date'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  elemental function str_clock(x,verbose) result(text)'//nl// &
        '    type(reading),intent(in) :: x'//nl// &
        '    logical,optional,intent(in) :: verbose'//nl// &
        '    character(8) :: text'//nl// &
        '    text = achar(48+x%hour)//'':''//achar(48+x%minute)'//nl// &
        '    if (present(verbose)) then'//nl// &
        '      if (verbose) text = trim(text)//''!'''//nl// &
        '    end if'//nl// &
        '  end function'//nl// &
        '  elemental function str_date(x) result(text)'//nl// &
        '    type(date_mark),intent(in) :: x'//nl// &
        '    character(8) :: text'//nl// &
        '    text = achar(48+x%number)'//nl// &
        '  end function'//nl// &
        '  subroutine report(values,order)'//nl// &
        '    type(stamp),intent(in) :: values(:)'//nl// &
        '    integer,intent(in) :: order(:)'//nl// &
        '    integer,allocatable :: jpos(:)'//nl// &
        '    integer :: i,i2,outu'//nl// &
        '    jpos=order'//nl// &
        '    i=1'//nl// &
        '    i2=3'//nl// &
        '    outu=6'//nl// &
        '    write (outu,''(a,1x,a,1x,a)'') trim(str(values(jpos(i))%clock)),&'//nl// &
        '      trim(str(values(max(1,i2-1))%clock,verbose=.true.)),trim(str(values(1)%other))'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use clock_strings,only:stamp,report'//nl// &
        '  implicit none'//nl// &
        '  type(stamp),allocatable :: values(:)'//nl// &
        '  integer :: order(3)'//nl// &
        '  allocate(values(4:6))'//nl// &
        '  values(4)%other%hour=1'//nl// &
        '  values(4)%other%minute=5'//nl// &
        '  values(5)%clock%hour=3'//nl// &
        '  values(5)%clock%minute=7'//nl// &
        '  values(6)%clock%hour=9'//nl// &
        '  values(6)%clock%minute=2'//nl// &
        '  order=[3,1,2]'//nl// &
        '  call report(values,order)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,k,j,b,sub,s,f,checks
    r=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse selected child generic actuals')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact owner index and child source')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached scalar snapshots')
    do k=1,good%ne
        if(.not.valid_selected_nested_scalar_value(good,k))cycle
        b=good%expressions(k)%left
        if(good%expressions(b)%kind/=ex_element)cycle
        r=k;exit
    end do
    call expect(r>0,'find selected child expression')
    s=good%expressions(b)%symbol;sub=good%expressions(b)%left
    f=1
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(s)%is_target=.true.
        case(2);bad%procedures(f)%is_pure=.false.
        case(3);bad%expressions(sub)%kind=ex_user_call
        case(4);bad%expressions(r)%parenthesized=.true.
        case(5);bad%expressions(r)%symbol=3 ! same nominal, wrong source
        case(6);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(7);bad%expressions(sub)%column=bad%expressions(sub)%column+1
        end select
        if(j<=4)call expect(.not.valid_record_component_uses(bad),'reject forged selected child use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged child actual occurrence')
        if(j<=4)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged scalar child in interpreter')
        end if
    end do
    print '(a,i0)','PASS: selected readonly child assertions: ',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
