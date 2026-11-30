! SPDX-License-Identifier: MIT
program test_record_local_prefix_membership_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module local_prefix_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        '  interface operator(.notin.)'//nl// &
        '    module procedure absent'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  pure logical function absent(x,items)'//nl// &
        '    type(cell),intent(in) :: x,items(:)'//nl// &
        '    integer :: j'//nl// &
        '    absent=.true.'//nl// &
        '    do j=1,size(items)'//nl// &
        '      if (x%key==items(j)%key) absent=.false.'//nl// &
        '    end do'//nl// &
        '  end function'//nl// &
        '  subroutine report(a)'//nl// &
        '    type(cell),intent(in) :: a(-1:,7:)'//nl// &
        '    type(cell),allocatable :: picked(:)'//nl// &
        '    integer :: last,row,col'//nl// &
        '    logical :: fresh'//nl// &
        '    allocate(picked(9:11))'//nl// &
        '    picked(9)%key=5'//nl// &
        '    picked(10)%key=7'//nl// &
        '    ! Third key intentionally not initialized, and not part of the prefix.'//nl// &
        '    row=-1'//nl// &
        '    col=7'//nl// &
        '    last=8'//nl// &
        '    fresh=a(row,col) .notin. picked(:last)'//nl// &
        '    write(*,''(l1)'') fresh'//nl// &
        '    last=10'//nl// &
        '    fresh=a(row,col) .notin. picked(:last)'//nl// &
        '    write(*,''(l1)'') fresh'//nl// &
        '    row=0'//nl// &
        '    col=8'//nl// &
        '    fresh=a(row,col) .notin. picked(:last)'//nl// &
        '    write(*,''(l1)'') fresh'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use local_prefix_m,only:cell,report'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: a(:,:)'//nl// &
        '  allocate(a(3:4,-3:-2))'//nl// &
        '  a(3,-3)%key=5'//nl// &
        '  a(3,-3)%spare=1'//nl// &
        '  a(4,-2)%key=6'//nl// &
        '  a(4,-2)%spare=2'//nl// &
        '  call report(a)'//nl// &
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
    sl=b
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(a)%symbol)%is_target=.true.
        case(2);bad%expressions(sl)%stride=bad%expressions(sl)%right
        case(3);bad%expressions(sl)%left=bad%expressions(sl)%right
        case(4);bad%procedures(good%expressions(r)%symbol)%is_pure=.false.
        case(5);bad%expressions(r)%op='.in.'
        case(6);bad%expressions(b)%column=bad%expressions(b)%column+1
        case(7);bad%symbols(good%expressions(b)%symbol)%is_target=.true.
        end select
        if(j/=5.and.j/=6)call expect(.not.valid_record_component_uses(bad),'reject forged membership use')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged membership source')
        if(j/=5.and.j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged membership in interpreter')
        end if
    end do
    print '(a,i0)','PASS: record local prefix membership assertions: ',checks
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
