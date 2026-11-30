! SPDX-License-Identifier: MIT
program test_readonly_integer_projection_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module date_model'//nl// &
        '  implicit none'//nl// &
        '  type :: date_t'//nl// &
        '    integer :: month, day, year'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine mirror(values,values_out)'//nl// &
        '    integer,intent(in) :: values(-3:)'//nl// &
        '    integer,allocatable,intent(out) :: values_out(:)'//nl// &
        '    integer :: i,n'//nl// &
        '    n=size(values)'//nl// &
        '    allocate(values_out(n))'//nl// &
        '    do i=1,n'//nl// &
        '      values_out(i)=values(i-4)'//nl// &
        '    end do'//nl// &
        '  end subroutine'//nl// &
        '  subroutine report(dates)'//nl// &
        '    type(date_t), intent(in) :: dates(-1:)'//nl// &
        '    integer,allocatable :: v(:)'//nl// &
        '    call mirror(12*dates%month+dates%year,v)'//nl// &
        '    write(*,''(i0)'') size(v)'//nl// &
        '    write(*,''(i0)'') v'//nl// &
        '    call mirror(dates%year,v)'//nl// &
        '    write(*,''(i0)'') v'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program inspect'//nl// &
        '  use date_model'//nl// &
        '  implicit none'//nl// &
        '  type(date_t),allocatable :: x(:),empty(:)'//nl// &
        '  allocate(x(4:6),empty(0))'//nl// &
        '  x(4)%month=12'//nl// &
        '  x(4)%year=2024'//nl// &
        '  x(5)%month=1'//nl// &
        '  x(5)%year=2025'//nl// &
        '  x(6)%month=2'//nl// &
        '  x(6)%year=2025'//nl// &
        '  call report(x)'//nl// &
        '  call report(empty)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,k,j,lo,hi,source_owner,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse projections')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest projection occurrences')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'staged readonly projection')
    do k=1,good%ne
        if(.not.valid_readonly_integer_projection(good,k))cycle
        r=k
        exit
    end do
    call expect(k<=good%ne,'find projection')
    source_owner=good%expressions(good%expressions(r)%left)%symbol
    do k=1,good%nc
        if(good%code(k)%op/=op_call)cycle
        if(.not.allocated(good%code(k)%items))cycle
        if(size(good%code(k)%items)/=2)cycle
        lo=good%code(k)%items(1)
        if(good%expressions(lo)%kind/=ex_binary)cycle
        pc=k;exit
    end do
    call expect(pc>0,'find arithmetic projected actual')
    hi=good%procedures(good%code(pc)%symbol)%args(1)
    do j=1,8
        bad=good
        select case(j)
        case(1);bad%symbols(source_owner)%is_target=.true.
        case(2);bad%symbols(hi)%dummy_intent=2
        case(3);bad%expressions(lo)%op='-'
        case(4);bad%code(pc)%op=op_print
        case(5);bad%code(pc)%lexical_block=1
        case(6);bad%expressions(r)%symbol=3 ! still integer, but wrong occurrence
        case(7);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(8);bad%expressions(lo)%rank=0
        end select
        if(j/=6.and.j/=7)call expect(.not.valid_record_component_uses(bad),'reject forged ownership/use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged source/projection metadata')
        if(j/=6.and.j/=7)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime ingress rejects forged projection')
        end if
    end do
    print '(a,i0)','PASS: read-only INTEGER projection assertions: ',checks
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
