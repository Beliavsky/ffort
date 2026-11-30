! SPDX-License-Identifier: MIT
program test_nested_integer_vector_decoder_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module calendar'//nl// &
        '  implicit none'//nl// &
        '  integer, parameter :: n = 4'//nl// &
        '  type :: date_t'//nl// &
        '    integer :: year'//nl// &
        '    integer :: month = 1'//nl// &
        '  end type'//nl// &
        '  type :: time_t'//nl// &
        '    integer :: hour, minute'//nl// &
        '  end type'//nl// &
        '  type :: stamp'//nl// &
        '    type(date_t) :: date'//nl// &
        '    type(time_t) :: time'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  function decode(values) result(s)'//nl// &
        '    integer, intent(in) :: values(:)'//nl// &
        '    type(stamp) :: s'//nl// &
        '    if (size(values) < n) then'//nl// &
        '      write(*,*) "short input:",size(values),"need",n'//nl// &
        '      stop'//nl// &
        '    end if'//nl// &
        '    s%date%year=values(1)'//nl// &
        '    s%time%hour=values(3)'//nl// &
        '    s%time%minute=values(n)'//nl// &
        '  end function'//nl// &
        '  function clock_wrapper() result(s)'//nl// &
        '    type(stamp) :: s'//nl// &
        '    integer :: values(8)'//nl// &
        '    call date_and_time(values=values)'//nl// &
        '    s=decode(values)'//nl// &
        '  end function'//nl// &
        '  subroutine report()'//nl// &
        '    type(stamp) :: s'//nl// &
        '    integer :: a(-2:1),b(4)'//nl// &
        '    a=[2024,99,8,46]'//nl// &
        '    b=[2031,88,16,15]'//nl// &
        '    s%date%month=9'//nl// &
        '    s=decode(a)'//nl// &
        '    write(*,''(4(i0,1x))'') s%date%year,s%date%month,s%time%hour,s%time%minute'//nl// &
        '    s=decode(b)'//nl// &
        '    write(*,''(4(i0,1x))'') s%date%year,s%date%month,s%time%hour,s%time%minute'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program test'//nl// &
        '  use calendar'//nl// &
        '  implicit none'//nl// &
        '  call report()'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,f,r,k,j,lo,typ,slot,param,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse decoder and whole stores')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest decoder sources')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached decode and overwrite')
    f=1;r=good%procedures(f)%result_symbol
    typ=good%symbols(r)%typ
    lo=good%procedures(f)%first;slot=good%procedures(f)%args(1)
    param=good%expressions(good%expressions(good%code(lo)%a)%right)%symbol
    call expect(valid_nested_integer_vector_producer(good,f,typ),'whole scope proof')
    do k=1,good%nc
        if(.not.valid_nested_scalar_result_store(good,good%code(k)))cycle
        pc=k;exit
    end do
    call expect(pc>0,'direct detached store')
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(slot)%is_target=.true.
        case(2);bad%code(lo)%target=bad%code(lo)%target-1
        case(3);bad%code(lo+2)%op=op_continue
        case(4);bad%code(lo+3)%op=op_call
        case(5);bad%symbols(param)%constant_value%i=9_int64
        case(6);bad%code(pc)%column=bad%code(pc)%column+1
        case(7);bad%expressions(bad%code(pc)%a)%parenthesized=.true.
        end select
        if(j<=5)call expect(.not.valid_nested_integer_vector_producer(bad,f,typ),'reject forged producer')
        if(j/=6)call expect(.not.valid_nested_scalar_result_store(bad,bad%code(pc)),'reject forged transfer')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged source')
        if(j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime rejects forged decoder')
        end if
    end do
    print '(a,i0)','PASS: nested integer vector decoder assertions: ',checks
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
