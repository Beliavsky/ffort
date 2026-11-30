! SPDX-License-Identifier: MIT
program test_integer_projection_assignment_guards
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
        '    integer :: years(size(dates))'//nl// &
        '    call mirror(12*dates%month+dates%year,v)'//nl// &
        '    write(*,''(i0)'') size(v)'//nl// &
        '    write(*,''(i0)'') v'//nl// &
        '    call mirror(dates%year,v)'//nl// &
        '    write(*,''(i0)'') v'//nl// &
        '    years=dates%year'//nl// &
        '    write(*,''(i0)'') size(years)'//nl// &
        '    write(*,''(i0)'') years'//nl// &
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
    integer::pc,r,k,j,owner,tgt,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse complete assignment')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest source assignment')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'staged projection assignment')
    do k=1,good%nc
        if(good%code(k)%op/=op_assign)cycle
        if(.not.valid_readonly_integer_projection(good,good%code(k)%a,owner=owner))cycle
        pc=k;r=good%code(k)%a
        exit
    end do
    call expect(pc>0,'find proof-bearing assignment')
    tgt=good%code(pc)%symbol
    call expect(integer_projection_automatic_owner(good,tgt,good%code(pc)%scope)==owner,'exact same source bound')
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(tgt)%is_target=.true.
        case(2);bad%symbols(tgt)%is_allocatable=.true.
        case(3);bad%symbols(tgt)%upper_expr=0
        case(4);bad%code(pc)%component=1
        case(5);bad%code(pc)%lexical_block=1
        case(6);bad%expressions(r)%symbol=1 ! still INTEGER, wrong component occurrence
        case(7);bad%expressions(r)%column=bad%expressions(r)%column+1
        end select
        if(j<=5)call expect(.not.valid_record_component_uses(bad),'reject forged whole assignment proof')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged assignment occurrence')
        if(j<=5)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime ingress rejects forged assignment')
        end if
    end do
    print '(a,i0)','PASS: INTEGER projection assignment assertions: ',checks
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
