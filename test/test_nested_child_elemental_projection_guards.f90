! SPDX-License-Identifier: MIT
program test_nested_child_elemental_projection_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module wrapped_days'//nl// &
        '  implicit none'//nl// &
        '  type :: dmy'//nl// &
        '    integer :: month,day,year'//nl// &
        '  end type'//nl// &
        '  type :: clock_t'//nl// &
        '    integer :: hour,minute'//nl// &
        '  end type'//nl// &
        '  type :: stamp'//nl// &
        '    type(dmy) :: date'//nl// &
        '    type(dmy) :: other'//nl// &
        '    type(clock_t) :: clock'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  elemental integer function code(d)'//nl// &
        '    type(dmy), intent(in) :: d'//nl// &
        '    code = 10000*d%year + 100*d%month + d%day'//nl// &
        '  end function'//nl// &
        '  subroutine collect(codes)'//nl// &
        '    integer, intent(in) :: codes(-3:)'//nl// &
        '    integer :: j'//nl// &
        '    write(*,''(i0)'') size(codes)'//nl// &
        '    do j=lbound(codes,1),ubound(codes,1)'//nl// &
        '      write(*,''(i0)'') codes(j)'//nl// &
        '    end do'//nl// &
        '  end subroutine'//nl// &
        '  subroutine report(src)'//nl// &
        '    type(stamp), intent(in) :: src(-2:)'//nl// &
        '    call collect(code(src%date))'//nl// &
        '    call collect(code(src%other))'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program inspect'//nl// &
        '  use wrapped_days, only: stamp,report'//nl// &
        '  implicit none'//nl// &
        '  type(stamp), allocatable :: src(:),empty(:)'//nl// &
        '  allocate(src(4:5),empty(0))'//nl// &
        '  src(4)%date%month=2'//nl// &
        '  src(4)%date%day=29'//nl// &
        '  src(4)%date%year=2024'//nl// &
        '  src(5)%date%month=7'//nl// &
        '  src(5)%date%day=4'//nl// &
        '  src(5)%date%year=2026'//nl// &
        '  src(4)%other%month=12'//nl// &
        '  src(4)%other%day=31'//nl// &
        '  src(4)%other%year=2049'//nl// &
        '  src(5)%other%month=1'//nl// &
        '  src(5)%other%day=1'//nl// &
        '  src(5)%other%year=2050'//nl// &
        '  call report(src)'//nl// &
        '  call report(empty)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,k,j,field,owner,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse nested child elemental projection')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact owner child and elemental consumer')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached per-position execution')
    do k=1,good%ne
        if(.not.valid_nested_child_projection_call(good,k))cycle
        pc=k;r=good%expressions(k)%args(1);exit
    end do
    call expect(pc>0,'find checked elemental projection')
    call expect(valid_nested_child_projection(good,r,owner,field),'exact child schema and owner')
    do j=1,8
        bad=good
        select case(j)
        case(1);bad%symbols(owner)%is_target=.true.
        case(2);bad%procedures(good%expressions(pc)%symbol)%is_pure=.false.
        case(3);bad%expressions(r)%rank=0
        case(4);bad%expressions(pc)%kind=ex_call
        case(5);bad%expressions(r)%right=r
        case(6);bad%expressions(r)%symbol=2 ! valid same nominal type, wrong occurrence
        case(7);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(8);bad%expressions(pc)%generic_id=1
        end select
        if(j/=6.and.j/=7)call expect(.not.valid_record_component_uses(bad),'reject forged projected use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged projected occurrence')
        if(j/=6.and.j/=7)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged projected metadata in interpreter')
        end if
    end do
    print '(a,i0)','PASS: nested child elemental projection assertions: ',checks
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
