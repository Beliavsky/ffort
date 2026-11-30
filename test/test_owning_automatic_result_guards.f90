! SPDX-License-Identifier: MIT
program test_owning_automatic_result_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module result_mod'//nl//'implicit none'//nl// &
      'type :: rec'//nl//'integer :: code=31'//nl//'real,allocatable :: xx(:)'//nl// &
      'logical,allocatable :: good(:)'//nl//'end type'//nl//'contains'//nl// &
      'function build(a,b) result(xret)'//nl//'type(rec),intent(in) :: a(:),b(:)'//nl// &
      'type(rec) :: xret(size(a))'//nl//'type(rec) :: item'//nl//'integer :: i'//nl// &
      'allocate(item%xx(-2:-2))'//nl//'item%xx(-2)=77.0'//nl// &
      'do i=1,size(a)'//nl//' xret(i)=item'//nl//'end do'//nl// &
      'item%xx(-2)=-9.0'//nl//'end function'//nl//'end module'//nl//'program test'//nl// &
      'use result_mod'//nl//'implicit none'//nl//'type(rec),allocatable :: first(:),second(:),got(:)'//nl// &
      'allocate(first(2),second(3))'//nl//'got=build(first,second)'//nl// &
      'if(size(got)/=2)error stop 1'//nl//'if(got(1)%xx(-2)/=77.0)error stop 2'//nl// &
      'if(got(2)%code/=31)error stop 3'//nl//'if(allocated(got(1)%good))error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,j,owner,xret,b,root,arg,putpc,receive,checks
    j=0;xret=0;b=0;putpc=0;receive=0;checks=0
    call parse_subset(source,p,d);call expect(d%code==0,'parser')
    call verify_frontend(source,p,d);call expect(d%code==0,'adapter')
    call execute_program(p,d,max_steps=500000_int64);call expect(d%code==0,'runtime')
    do i=1,p%ns
        if(p%symbols(i)%name=='xret')xret=i
        if(p%symbols(i)%name=='b')b=i
    end do
    call expect(min(xret,b)>0,'found symbols')
    do i=1,p%nc
        if(p%code(i)%op/=op_assign)cycle
        if(p%code(i)%symbol==xret)putpc=i
        if(p%symbols(p%code(i)%symbol)%name=='got')receive=i
    end do
    call expect(min(putpc,receive)>0,'found stores')
    owner=p%symbols(xret)%scope
    root=p%symbols(xret)%upper_expr
    arg=p%expressions(root)%args(1)
    call expect(valid_intrinsic_owning_result_array(p,xret,owner),'shape proof')
    call expect(valid_intrinsic_owning_element_assignment(p,p%code(putpc)),'scalar source replacement proof')
    call expect(valid_flat_record_result_assignment(p,p%code(receive)),'direct whole result transfer proof')
    do j=1,7
        bad=p
        select case(j)
        case(1);bad%expressions(arg)%parenthesized=.true.
        case(2);bad%symbols(xret)%upper_bound=5
        case(3);bad%expressions(root)%scope=0
        case(4);bad%symbols(p%expressions(arg)%symbol)%is_optional=.true.
        case(5);bad%code(putpc)%b=0
        case(6);bad%expressions(p%code(receive)%a)%parenthesized=.true.
        case(7);bad%expressions(arg)%symbol=b
        end select
        if(j<7)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime rejects forged metadata')
        else
            call expect(valid_intrinsic_owning_result_array(bad,xret,owner),'alternate same-schema dummy is structurally valid')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source proof rejects forged metadata')
    end do
    print '(a,i0)','PASS owning automatic result native assertions: ',checks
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
