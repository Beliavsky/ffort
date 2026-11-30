! SPDX-License-Identifier: MIT
program test_distinct_record_out_gather_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module reorder_m'//nl// &
        '  implicit none'//nl// &
        '  type :: rec'//nl// &
        '    integer :: key'//nl// &
        '    integer :: id'//nl// &
        '  end type'//nl// &
        '  interface set_alloc'//nl// &
        '    module procedure assign'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  pure subroutine assign(x,y)'//nl// &
        '    type(rec),intent(in) :: x(:)'//nl// &
        '    type(rec),allocatable,intent(out) :: y(:)'//nl// &
        '    allocate(y(size(x)))'//nl// &
        '    y=x'//nl// &
        '  end subroutine'//nl// &
        '  subroutine reverse(n,y)'//nl// &
        '    integer,intent(in) :: n'//nl// &
        '    type(rec),allocatable,intent(out) :: y(:)'//nl// &
        '    integer,allocatable :: ipos(:)'//nl// &
        '    type(rec), allocatable :: tmp(:)'//nl// &
        '    allocate(y(-2:0),ipos(-7:-8+n))'//nl// &
        '    y(-2)%key=10'//nl// &
        '    y(-2)%id=600'//nl// &
        '    y(-1)%key=20'//nl// &
        '    y(-1)%id=610'//nl// &
        '    y(0)%key=30'//nl// &
        '    y(0)%id=620'//nl// &
        '    if (n==3) then'//nl// &
        '      ipos(-7)=0'//nl// &
        '      ipos(-6)=-2'//nl// &
        '      ipos(-5)=0'//nl// &
        '    end if'//nl// &
        '    tmp=y(ipos)'//nl// &
        '    call set_alloc(tmp,y)'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use reorder_m,only:rec,reverse'//nl// &
        '  implicit none'//nl// &
        '  type(rec),allocatable :: y(:)'//nl// &
        '  call reverse(3,y)'//nl// &
        '  print *, size(y),lbound(y,1),y(1)%key,y(2)%id,y(3)%id'//nl// &
        '  call reverse(0,y)'//nl// &
        '  print *, allocated(y),size(y)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,a,x,y,b,j,checks
    checks=0;j=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do pc=1,good%nc
        if(valid_local_record_gather_assignment(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    a=good%code(pc)%a;x=good%expressions(a)%symbol;y=good%code(pc)%symbol;b=good%expressions(a)%left
    call expect(valid_out_record_gather(good,a))
    do j=1,6
        bad=good
        select case(j)
        case(1);bad%symbols(x)%is_target=.true.
        case(2);bad%symbols(y)%is_target=.true.
        case(3);bad%code(pc)%symbol=x
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%expressions(a)%parenthesized=.true.
        case(6);bad%symbols(good%expressions(b)%symbol)%is_target=.true.
        end select
        if(j/=4)call expect(.not.valid_local_record_gather_assignment(bad,bad%code(pc)))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
        if(j/=4)call expect(.not.valid_record_component_uses(bad))
    end do
    print '(a,i0)','PASS: distinct record OUT gather assertions: ',checks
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
