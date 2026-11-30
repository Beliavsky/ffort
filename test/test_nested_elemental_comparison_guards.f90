! SPDX-License-Identifier: MIT
program test_nested_elemental_comparison_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module nested_equality_reference'//nl// &
        '  implicit none'//nl// &
        '  type :: stamp'//nl// &
        '    integer :: month=1, day=1'//nl// &
        '  end type'//nl// &
        '  type :: clock_face'//nl// &
        '    integer :: hour=0, minute=0'//nl// &
        '  end type'//nl// &
        '  type :: event'//nl// &
        '    type(stamp) :: date'//nl// &
        '    type(clock_face) :: clock'//nl// &
        '  end type'//nl// &
        '  interface operator(==)'//nl// &
        '    module procedure same_stamp,same_clock,same_event'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  elemental logical function same_stamp(a,b) result(tf)'//nl// &
        '    type(stamp), intent(in) :: a,b'//nl// &
        '    tf=a%month==b%month .and. a%day==b%day'//nl// &
        '  end function'//nl// &
        '  elemental logical function same_clock(a,b) result(tf)'//nl// &
        '    type(clock_face), intent(in) :: a,b'//nl// &
        '    tf=a%hour==b%hour .and. a%minute==b%minute'//nl// &
        '  end function'//nl// &
        '  elemental logical function same_event(a,b) result(tf)'//nl// &
        '    type(event), intent(in) :: a,b'//nl// &
        '    tf=a%date==b%date .and. a%clock==b%clock'//nl// &
        '  end function'//nl// &
        '  pure logical function contains_event(key,bank) result(tf)'//nl// &
        '    type(event), intent(in) :: key, bank(-7:)'//nl// &
        '    tf=any(key==bank)'//nl// &
        '  end function'//nl// &
        '  pure logical function mask_agrees(key,bank,expected) result(tf)'//nl// &
        '    type(event), intent(in) :: key, bank(3:)'//nl// &
        '    logical, intent(in) :: expected(:)'//nl// &
        '    tf=all((key==bank) .eqv. expected)'//nl// &
        '  end function'//nl// &
        'end module'//nl// &
        'program verify_nested_equality'//nl// &
        '  use nested_equality_reference, only: stamp,clock_face,event,contains_event,mask_agrees'//nl// &
        '  implicit none'//nl// &
        '  type(event), allocatable :: both_near(:),with_last(:),empty(:)'//nl// &
        '  type(event) :: key'//nl// &
        '  logical :: controls(3)'//nl// &
        '  allocate(both_near(4:5),with_last(-3:-1),empty(0))'//nl// &
        '  both_near(4)%clock%minute=1'//nl// &
        '  both_near(5)%date%day=2'//nl// &
        '  with_last(-3)%clock%minute=1'//nl// &
        '  with_last(-2)%date%day=2'//nl// &
        '  controls=[.false.,.false.,.true.]'//nl// &
        '  write(*,''(l1)'') mask_agrees(key,with_last,controls)'//nl// &
        '  write(*,''(3(l1,1x))'') contains_event(key,both_near),contains_event(key,with_last),contains_event(key,empty)'//nl// &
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
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(b)%symbol)%is_target=.true.
        case(2);bad%expressions(b)%parenthesized=.true.
        case(3);bad%expressions(r)%rank=0
        case(4);bad%expressions(r)%column=good%expressions(r)%column+1
        case(5);bad%expressions(a)%column=good%expressions(a)%column+1
        end select
        if(j<=3)call expect(.not.valid_elemental_record_comparison(bad,r))
        if(j<=3)call expect(.not.valid_record_component_uses(bad))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: nested elemental comparison assertions: ',checks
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
