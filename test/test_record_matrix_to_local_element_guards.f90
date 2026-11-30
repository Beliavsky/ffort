! SPDX-License-Identifier: MIT
program test_record_matrix_to_local_element_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module matrix_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine report(a,row,col)'//nl// &
        '    type(cell),intent(in) :: a(-1:,7:)'//nl// &
        '    integer,intent(in) :: row,col'//nl// &
        '    type(cell),allocatable :: picked(:)'//nl// &
        '    integer :: i'//nl// &
        '    allocate(picked(9:11))'//nl// &
        '    picked(9)%key=19'//nl// &
        '    picked(11)%key=21'//nl// &
        '    picked(10)%spare=88'//nl// &
        '    i=10'//nl// &
        '    picked(i)=a(row,col)'//nl// &
        '    print *, picked(9)%key,picked(10)%key,picked(11)%key'//nl// &
        '    picked(10)%key=-3'//nl// &
        '    print *, a(row,col)%key,picked(10)%key'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use matrix_m,only:cell,report'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: a(:,:)'//nl// &
        '  allocate(a(3:4,-3:-2))'//nl// &
        '  a(3,-3)%key=5'//nl// &
        '  a(4,-2)%key=6'//nl// &
        '  call report(a,0,8)'//nl// &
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
        if(valid_matrix_to_local_record_element_store(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    a=good%code(pc)%a
    x=good%expressions(a)%symbol
    do j=1,6
        bad=good
        select case(j)
        case(1);bad%symbols(x)%is_target=.true.
        case(2);bad%symbols(good%code(pc)%symbol)%is_target=.true.
        case(3);bad%code(pc)%b=good%expressions(a)%left
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%expressions(a)%left=good%expressions(a)%right
        case(6);bad%expressions(a)%left=good%expressions(a)%right
                bad%expressions(a)%right=good%expressions(a)%left
        end select
        if(j/=4.and.j/=6)call expect(.not.valid_matrix_to_local_record_element_store(bad,bad%code(pc)))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: matrix-to-local record element assertions: ',checks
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
