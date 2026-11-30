! SPDX-License-Identifier: MIT
program test_matrix_out_relation_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module matrix_out_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        '  interface operator(==)'//nl// &
        '    module procedure same'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  elemental logical function same(a,b)'//nl// &
        '    type(cell),intent(in) :: a,b'//nl// &
        '    same=a%key==b%key'//nl// &
        '  end function'//nl// &
        '  subroutine report(mat,dst)'//nl// &
        '    type(cell),intent(in) :: mat(-1:,7:)'//nl// &
        '    type(cell),allocatable,intent(out) :: dst(:)'//nl// &
        '    integer :: i,j'//nl// &
        '    allocate(dst(9:10))'//nl// &
        '    i=9'//nl// &
        '    j=10'//nl// &
        '    dst(i)%key=mat(-1,7)%key'//nl// &
        '    dst(j)%key=17'//nl// &
        '    write(*,''(3(l1,1x))'') mat(-1,7)==dst(i),mat(0,8)==dst(i),dst(j)==mat(0,8)'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use matrix_out_m,only:cell,report'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: mat(:,:),dst(:)'//nl// &
        '  allocate(mat(3:4,-3:-2))'//nl// &
        '  mat(3,-3)%key=11'//nl// &
        '  mat(4,-2)%key=17'//nl// &
        '  call report(mat,dst)'//nl// &
        '  print *, lbound(dst,1),dst(9)%key,dst(10)%key'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,j,checks,a,b
    j=0;checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do r=1,good%ne
        if(valid_binary_matrix_comparison(good,r))exit
    end do
    call expect(r<=good%ne)
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)
    call expect(valid_matrix_comparison_operand(good,a))
    call expect(valid_flat_out_relation_operand(good,b))
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(b)%symbol)%is_target=.true.
        case(2);bad%expressions(b)%parenthesized=.true.
        case(3);bad%expressions(r)%rank=1
        case(4);bad%expressions(good%expressions(b)%left)%column=good%expressions(good%expressions(b)%left)%column+1
        case(5);bad%symbols(good%expressions(b)%symbol)%dummy_intent=1
        end select
        if(j/=4)call expect(.not.valid_binary_matrix_comparison(bad,r))
        if(j/=4)call expect(.not.valid_record_component_uses(bad))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: matrix and OUT vector comparison assertions: ',checks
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
