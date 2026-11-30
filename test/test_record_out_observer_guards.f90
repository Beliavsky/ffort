! SPDX-License-Identifier: MIT
program test_record_out_observer_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module observer_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine see(a,n,total)'//nl// &
        '    type(cell),intent(in) :: a(-2:)'//nl// &
        '    integer,intent(out) :: n,total'//nl// &
        '    integer :: j'//nl// &
        '    n=size(a)'//nl// &
        '    total=0'//nl// &
        '    do j=-2,-3+n'//nl// &
        '      total=total+a(j)%key'//nl// &
        '    end do'//nl// &
        '  end subroutine'//nl// &
        '  subroutine fill(n,y,count,total)'//nl// &
        '    integer,intent(in) :: n'//nl// &
        '    type(cell),allocatable,intent(out) :: y(:)'//nl// &
        '    integer,intent(out) :: count,total'//nl// &
        '    allocate(y(8:7+n))'//nl// &
        '    if (n>0) then'//nl// &
        '      y(8)%key=7'//nl// &
        '      y(9)%key=11'//nl// &
        '    end if'//nl// &
        '    call see(y,count,total)'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use observer_m,only:cell,fill'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: a(:)'//nl// &
        '  integer :: n,total'//nl// &
        '  call fill(2,a,n,total)'//nl// &
        '  print *, lbound(a,1),n,total,a(9)%key'//nl// &
        '  call fill(0,a,n,total)'//nl// &
        '  print *, allocated(a),size(a),n,total'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,a,x,j,f,s,checks
    checks=0;j=0;a=0;s=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do pc=1,good%nc
        if(good%code(pc)%op/=op_call.or..not.allocated(good%code(pc)%items))cycle
        f=good%code(pc)%symbol
        if(f<1.or.f>good%np.or.size(good%code(pc)%items)<1)cycle
        if(.not.allocated(good%procedures(f)%args))cycle
        if(size(good%procedures(f)%args)<1)cycle
        a=good%code(pc)%items(1);s=good%procedures(f)%args(1)
        if(valid_record_out_observer_call(good,good%code(pc),a,s,1,good%code(pc)%scope))exit
    end do
    call expect(pc<=good%nc)
    x=good%expressions(a)%symbol
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%symbols(x)%is_target=.true.
        case(2);bad%symbols(s)%is_target=.true.
        case(3);bad%symbols(s)%dummy_intent=3
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%code(pc)%bound_type=1
        end select
        if(j/=4)call expect(.not.valid_record_out_observer_call(bad,bad%code(pc),a,s,1,bad%code(pc)%scope))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: record OUT observation assertions: ',checks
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
