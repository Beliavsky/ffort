! SPDX-License-Identifier: MIT
program test_record_prefix_membership_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module chrono'//nl// &
        '  implicit none'//nl// &
        '  type :: stamp'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        '  interface operator(.notin.)'//nl// &
        '    module procedure absent'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  pure logical function absent(x,values)'//nl// &
        '    type(stamp),intent(in) :: x,values(:)'//nl// &
        '    integer :: j'//nl// &
        '    absent=.true.'//nl// &
        '    do j=1,size(values)'//nl// &
        '      if(x%key==values(j)%key) absent=.false.'//nl// &
        '    end do'//nl// &
        '  end function'//nl// &
        '  subroutine distinct(xx,yy)'//nl// &
        '    type(stamp),intent(in) :: xx(-2:)'//nl// &
        '    type(stamp),allocatable,intent(out) :: yy(:)'//nl// &
        '    integer,allocatable :: picks(:)'//nl// &
        '    integer :: i,n'//nl// &
        '    allocate(picks(-3:size(xx)-4))'//nl// &
        '    n=-4'//nl// &
        '    do i=lbound(xx,1),ubound(xx,1)'//nl// &
        '      if(xx(i) .notin. xx(picks(:n))) then'//nl// &
        '        n=n+1'//nl// &
        '        picks(n)=i'//nl// &
        '      end if'//nl// &
        '    end do'//nl// &
        '    allocate(yy(n+4))'//nl// &
        '    if(n>=-3) yy=xx(picks(:n))'//nl// &
        '  end subroutine'//nl// &
        '  subroutine prove_repeat(xx)'//nl// &
        '    type(stamp),intent(in) :: xx(-2:)'//nl// &
        '    integer,allocatable :: picks(:)'//nl// &
        '    integer :: n'//nl// &
        '    logical :: found'//nl// &
        '    allocate(picks(5:8))'//nl// &
        '    picks=[-1,-1,-2,0]'//nl// &
        '    n=8'//nl// &
        '    found=xx(1) .notin. xx(picks(:n))'//nl// &
        '    write(*,''(l1)'') found'//nl// &
        '    found=xx(-1) .notin. xx(picks(:n))'//nl// &
        '    write(*,''(l1)'') found'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use chrono,only:stamp,distinct,prove_repeat'//nl// &
        '  implicit none'//nl// &
        '  type(stamp),allocatable :: xx(:),yy(:),empty(:)'//nl// &
        '  integer :: i'//nl// &
        '  allocate(xx(6:9),empty(0))'//nl// &
        '  xx(6)%key=5'//nl// &
        '  xx(6)%spare=1'//nl// &
        '  xx(7)%key=3'//nl// &
        '  xx(7)%spare=2'//nl// &
        '  xx(8)%key=5'//nl// &
        '  xx(8)%spare=3'//nl// &
        '  xx(9)%key=7'//nl// &
        '  xx(9)%spare=4'//nl// &
        '  call distinct(xx,yy)'//nl// &
        '  write(*,''(i0)'') size(yy)'//nl// &
        '  do i=1,size(yy)'//nl// &
        '    write(*,''(i0,1x,i0)'') yy(i)%key,yy(i)%spare'//nl// &
        '  end do'//nl// &
        '  call prove_repeat(xx)'//nl// &
        '  call distinct(empty,yy)'//nl// &
        '  write(*,''(i0)'') size(yy)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,j,k,a,b,sl,checks
    r=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse prefix gather and membership')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact prefix in both routes')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached membership and final assignment')
    do k=1,good%ne
        if(.not.valid_record_gather_operator(good,k))cycle
        r=k;exit
    end do
    call expect(r>0,'find checked membership operator')
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)
    sl=good%expressions(b)%left
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(a)%symbol)%is_target=.true.
        case(2);bad%expressions(sl)%stride=bad%expressions(sl)%right
        case(3);bad%expressions(sl)%left=bad%expressions(sl)%right
        case(4);bad%procedures(good%expressions(r)%symbol)%is_pure=.false.
        case(5);bad%expressions(r)%op='.in.'
        case(6);bad%expressions(b)%column=bad%expressions(b)%column+1
        case(7);bad%expressions(b)%parenthesized=.true.
        end select
        if(j/=5.and.j/=6)call expect(.not.valid_record_component_uses(bad),'reject forged membership use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged membership source')
        if(j/=5.and.j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged membership in interpreter')
        end if
    end do
    print '(a,i0)','PASS: record prefix membership assertions: ',checks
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
