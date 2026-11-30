! SPDX-License-Identifier: MIT
program test_automatic_record_prefix_comparison_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module unique_prefix'//nl// &
        '  implicit none'//nl// &
        '  type :: clock_face'//nl// &
        '    integer :: h=0,m=0'//nl// &
        '  end type'//nl// &
        '  interface operator(/=)'//nl// &
        '    module procedure unequal'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  elemental logical function unequal(a,b) result(tf)'//nl// &
        '    type(clock_face),intent(in) :: a,b'//nl// &
        '    tf=a%h/=b%h .or. a%m/=b%m'//nl// &
        '  end function'//nl// &
        ''//nl// &
        '  subroutine first_occurrences(ivec,nuniq,signature)'//nl// &
        '    type(clock_face),intent(in) :: ivec(:)'//nl// &
        '    integer,intent(out) :: nuniq,signature'//nl// &
        '    integer :: i, ipos_(size(ivec))'//nl// &
        '    ipos_=-777'//nl// &
        '    nuniq=0'//nl// &
        '    signature=0'//nl// &
        '    do i=1,size(ivec)'//nl// &
        '      if(all(ivec(i)/=ivec(ipos_(:nuniq))))then'//nl// &
        '        nuniq=nuniq+1'//nl// &
        '        ipos_(nuniq)=i'//nl// &
        '        signature=10*signature+i'//nl// &
        '      end if'//nl// &
        '    end do'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program run_unique_prefix'//nl// &
        '  use unique_prefix'//nl// &
        '  implicit none'//nl// &
        '  type(clock_face),allocatable :: data(:),empty_rows(:)'//nl// &
        '  integer :: nuniq,signature'//nl// &
        '  allocate(data(-6:-1),empty_rows(0))'//nl// &
        '  data(-6)%h=2'//nl// &
        '  data(-6)%m=7'//nl// &
        '  data(-5)%h=2'//nl// &
        '  data(-5)%m=8'//nl// &
        '  data(-4)%h=2'//nl// &
        '  data(-4)%m=7'//nl// &
        '  data(-3)%h=4'//nl// &
        '  data(-3)%m=7'//nl// &
        '  data(-2)%h=2'//nl// &
        '  data(-2)%m=8'//nl// &
        '  data(-1)%h=4'//nl// &
        '  data(-1)%m=7'//nl// &
        '  call first_occurrences(data,nuniq,signature)'//nl// &
        '  write(*,''(2(i0,1x))'') nuniq,signature'//nl// &
        '  call first_occurrences(empty_rows,nuniq,signature)'//nl// &
        '  write(*,''(2(i0,1x))'') nuniq,signature'//nl// &
        '  data(-1)%m=9'//nl// &
        '  call first_occurrences(data,nuniq,signature)'//nl// &
        '  write(*,''(2(i0,1x))'') nuniq,signature'//nl// &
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
        if(valid_elemental_record_comparison(good,r))exit
    end do
    call expect(r<=good%ne)
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)
    call expect(auto_record_prefix_comparison_operands(good,r))
    call expect(valid_auto_record_prefix_gather(good,b))
    do j=1,6
        bad=good
        associate(sel=>bad%expressions(good%expressions(b)%left))
        select case(j)
        case(1);bad%symbols(sel%symbol)%is_target=.true.
        case(2);bad%symbols(sel%symbol)%is_automatic=.false.
        case(3);sel%left=sel%right
        case(4);bad%expressions(sel%right)%column=bad%expressions(sel%right)%column+1
        case(5);bad%expressions(a)%parenthesized=.true.
        case(6);bad%expressions(r)%op='=='
        end select
        end associate
        if(j/=4)call expect(.not.valid_elemental_record_comparison(bad,r))
        if(j/=4)call expect(.not.valid_record_component_uses(bad))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: automatic record prefix comparison assertions: ',checks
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
