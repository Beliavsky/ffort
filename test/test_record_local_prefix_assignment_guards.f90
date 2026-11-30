! SPDX-License-Identifier: MIT
program test_record_local_prefix_assignment_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module local_prefix_copy_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine copy_prefix(n,m,picked)'//nl// &
        '    integer,intent(in) :: n,m'//nl// &
        '    type(cell),allocatable,intent(out) :: picked(:)'//nl// &
        '    type(cell),allocatable :: local(:)'//nl// &
        '    allocate(local(-2:1))'//nl// &
        '    local(-2)%key=7'//nl// &
        '    local(-1)%key=8'//nl// &
        '    local(-2)%spare=17'//nl// &
        '    local(-1)%spare=18'//nl// &
        '    allocate(picked(8:7+m))'//nl// &
        '    picked=local(:n)'//nl// &
        '    local(-2)%key=999'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use local_prefix_copy_m,only:cell,copy_prefix'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: a(:)'//nl// &
        '  call copy_prefix(-1,2,a)'//nl// &
        '  print *, lbound(a,1),size(a),a(8)%key,a(9)%spare'//nl// &
        '  call copy_prefix(-1,1,a)'//nl// &
        '  print *, lbound(a,1),size(a),a(1)%key,a(2)%spare'//nl// &
        '  call copy_prefix(-3,1,a)'//nl// &
        '  print *, allocated(a),lbound(a,1),size(a)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,a,x,j,checks
    checks=0;j=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do pc=1,good%nc
        if(valid_record_vector_assignment(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    a=good%code(pc)%a
    x=good%expressions(a)%symbol
    call expect(valid_local_record_prefix(good,a))
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%symbols(x)%is_target=.true.
        case(2);bad%symbols(good%code(pc)%symbol)%is_target=.true.
        case(3);bad%expressions(a)%left=good%expressions(a)%right
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%expressions(a)%stride=good%expressions(a)%right
        end select
        if(j/=4)call expect(.not.valid_record_vector_assignment(bad,bad%code(pc)))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: record local prefix assignment assertions: ',checks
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
