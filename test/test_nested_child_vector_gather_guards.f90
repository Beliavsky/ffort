! SPDX-License-Identifier: MIT
program test_nested_child_vector_gather_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module regroup'//nl// &
        '  implicit none'//nl// &
        '  type :: stamp'//nl// &
        '    integer :: month=0, day=0, year=0'//nl// &
        '  end type'//nl// &
        '  type :: clock_t'//nl// &
        '    integer :: hour,minute'//nl// &
        '  end type'//nl// &
        '  type :: wrapped'//nl// &
        '    type(stamp) :: date'//nl// &
        '    type(stamp) :: other'//nl// &
        '    type(clock_t) :: clock'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine take_cells(xx,indices,yy,pre_length)'//nl// &
        '    type(wrapped), intent(in) :: xx(-2:)'//nl// &
        '    integer, intent(in) :: indices(:)'//nl// &
        '    type(stamp), allocatable, intent(out) :: yy(:)'//nl// &
        '    integer, allocatable :: ipos(:)'//nl// &
        '    integer, intent(in) :: pre_length'//nl// &
        '    ipos=indices'//nl// &
        '    allocate(yy(8:7+pre_length))'//nl// &
        '    yy=xx(ipos)%date'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program inspect_gather'//nl// &
        '  use regroup, only: stamp,wrapped,take_cells'//nl// &
        '  implicit none'//nl// &
        '  type(stamp), allocatable :: res(:)'//nl// &
        '  type(wrapped),allocatable :: src(:)'//nl// &
        '  integer :: selection(4), empty(0), j'//nl// &
        '  allocate(src(5:8),res(0:1))'//nl// &
        '  src(5)%date%month=2'//nl// &
        '  src(5)%date%day=29'//nl// &
        '  src(5)%date%year=2024'//nl// &
        '  src(6)%date%month=3'//nl// &
        '  src(6)%date%day=1'//nl// &
        '  src(6)%date%year=2024'//nl// &
        '  src(7)%date%month=7'//nl// &
        '  src(7)%date%day=4'//nl// &
        '  src(7)%date%year=2025'//nl// &
        '  src(8)%date%month=1'//nl// &
        '  src(8)%date%day=2'//nl// &
        '  src(8)%date%year=2031'//nl// &
        '  src(8)%other%year=-5'//nl// &
        '  selection=[1,-2,1,-1]'//nl// &
        '  call take_cells(src,selection,res,4)'//nl// &
        '  write(*,''(2(i0,1x))'') size(res),lbound(res,1)'//nl// &
        '  do j=lbound(res,1),ubound(res,1)'//nl// &
        '    write(*,''(3(i0,1x))'') res(j)%month,res(j)%day,res(j)%year'//nl// &
        '  end do'//nl// &
        '  res(8)%year=-77'//nl// &
        '  write(*,''(3(i0,1x))'') res(8)%year,res(10)%year,src(8)%date%year'//nl// &
        '  call take_cells(src,selection,res,1)'//nl// &
        '  write(*,''(3(i0,1x))'') size(res),lbound(res,1),res(1)%year'//nl// &
        '  call take_cells(src,empty,res,0)'//nl// &
        '  write(*,''(l1,1x,i0)'') allocated(res),size(res)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,k,j,g,slot,owner,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse selected nested child assignment')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact owner selector and child')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'detached per-position selected child')
    do k=1,good%nc
        r=good%code(k)%a
        if(.not.valid_nested_child_gather(good,r))cycle
        pc=k;exit
    end do
    call expect(pc>0,'find checked selected child gather')
    g=good%expressions(r)%left;slot=good%expressions(g)%left;owner=good%expressions(g)%symbol
    do j=1,9
        bad=good
        select case(j)
        case(1);bad%symbols(owner)%is_target=.true.
        case(2);bad%symbols(bad%expressions(slot)%symbol)%is_target=.true.
        case(3);bad%expressions(g)%triplet(1)=.true.
        case(4);bad%code(pc)%component=1
        case(5);bad%expressions(r)%symbol=3
        case(6);bad%expressions(r)%symbol=2 ! same nominal, wrong occurrence
        case(7);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(8);bad%code(pc)%op=op_print
        case(9);bad%code(pc)%a=g ! no whole parent escape
        end select
        if(j/=6.and.j/=7)call expect(.not.valid_record_component_uses(bad),'reject forged selected use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged selected syntax')
        if(j/=6.and.j/=7)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged selected metadata in interpreter')
        end if
    end do
    print '(a,i0)','PASS: nested child vector gather assertions: ',checks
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
