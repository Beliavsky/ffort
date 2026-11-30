! SPDX-License-Identifier: MIT
program test_flat_record_concat_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module dates_m'//nl// &
        '  implicit none'//nl// &
        '  type :: date_t'//nl// &
        '    integer :: year,day'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine print_vector(values)'//nl// &
        '    type(date_t),intent(in) :: values(-2:)'//nl// &
        '    integer :: j'//nl// &
        '    write(*,''(i0)'') size(values)'//nl// &
        '    do j=lbound(values,1),ubound(values,1)'//nl// &
        '      write(*,''(i0)'') values(j)%year'//nl// &
        '    end do'//nl// &
        '  end subroutine'//nl// &
        '  subroutine forward(a,b)'//nl// &
        '    type(date_t),intent(in) :: a(-1:),b(5:)'//nl// &
        '    call print_vector([a,b])'//nl// &
        '    call print_vector([b,a,b])'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use dates_m,only:date_t,forward'//nl// &
        '  implicit none'//nl// &
        '  type(date_t),allocatable :: a(:),b(:),empty(:)'//nl// &
        '  allocate(a(12:13),b(-4:-2),empty(0))'//nl// &
        '  a(12)%year=2024'//nl// &
        '  a(13)%year=2025'//nl// &
        '  b(-4)%year=2030'//nl// &
        '  b(-3)%year=2031'//nl// &
        '  b(-2)%year=2032'//nl// &
        '  call forward(a,b)'//nl// &
        '  call forward(a,empty)'//nl// &
        '  call forward(empty,b)'//nl// &
        '  call forward(empty,empty)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,j,k,a,b,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse concatenated record actual')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact brackets and source order')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached constructor at CALL')
    do k=1,good%nc
        if(good%code(k)%op/=op_call)cycle
        if(.not.allocated(good%code(k)%items))cycle
        r=good%code(k)%items(1)
        if(.not.valid_record_concat_descriptor(good,r))cycle
        pc=k;exit
    end do
    call expect(pc>0,'find exact constructor actual')
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(a)%symbol)%is_target=.true.
        case(2);bad%expressions(r)%args(1)=r
        case(3);bad%expressions(r)%args=[(a,k=1,17)]
        case(4);bad%code(pc)%op=op_print
        case(5);bad%expressions(r)%args=[b,a]
        case(6);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(7);bad%expressions(r)%parenthesized=.true.
        end select
        if(j/=5.and.j/=6)call expect(.not.valid_record_component_uses(bad),'reject forged record constructor use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged constructor source')
        if(j/=5.and.j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged constructor in interpreter')
        end if
    end do
    print '(a,i0)','PASS: flat record constructor assertions: ',checks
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
