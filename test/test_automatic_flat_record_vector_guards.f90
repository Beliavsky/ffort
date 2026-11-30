! SPDX-License-Identifier: MIT
program test_automatic_flat_record_vector_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, evaluate_constant
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module chronology'//nl//'implicit none'//nl// &
      'type :: dates'//nl//'integer :: dd, mm'//nl//'end type'//nl// &
      'type :: months'//nl//'integer :: y=2000'//nl//'end type'//nl//'contains'//nl// &
      'subroutine inspect(x, y)'//nl//'type(dates), intent(in) :: x(:), y(:)'//nl// &
      'type(months) :: v(size(x))'//nl//'character(len=20) :: label'//nl//'label=""'//nl// &
      'if(size(v)/=2) error stop 1'//nl// &
      'if(v(2)%y/=2000) error stop 2'//nl//'end subroutine'//nl//'end module'//nl// &
      'program test'//nl//'use chronology'//nl//'implicit none'//nl// &
      'type(dates), allocatable::a(:),b(:)'//nl//'allocate(a(2),b(3))'//nl// &
      'call inspect(a,b)'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    type(value_t)::constant
    integer::j,k,local,x,y,width,owner,root,arg,checks
    j=0;checks=0;local=0;x=0;y=0;width=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse fixture')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind fixture')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute fixture')
    do k=1,good%ns
        if(good%symbols(k)%name=='v')local=k
        if(good%symbols(k)%name=='x')x=k
        if(good%symbols(k)%name=='y')y=k
        if(good%symbols(k)%name=='label')width=good%symbols(k)%length_expr
    end do
    call expect(min(local,x,y,width)>0,'find fixture anchors')
    owner=good%symbols(local)%scope
    root=good%symbols(local)%upper_expr
    arg=good%expressions(root)%args(1)
    call expect(valid_local_automatic_flat_record_vector(good,local,good%symbols(local)%scope),'shared shape proof')
    do j=1,7
        bad=good
        select case(j)
        case(1);bad%expressions(arg)%parenthesized=.true.
        case(2);bad%symbols(local)%upper_bound=9_int64
        case(3);bad%symbols(local)%lower_bound=0_int64
        case(4);bad%expressions(root)%scope=0
        case(5);bad%expressions(root)%intrinsic_mask=3
        case(6);bad%expressions(arg)%symbol=local
        case(7);bad%expressions(arg)%symbol=y
        end select
        if(j<7)then
            call expect(.not.valid_local_automatic_flat_record_vector(bad,local,good%symbols(local)%scope),'reject forged profile')
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject malformed runtime before body')
        else
            call expect(valid_local_automatic_flat_record_vector(bad,local,good%symbols(local)%scope), &
                        'same-schema other dummy is a valid IR shape, not the source occurrence')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject malformed or substituted bound source')
    end do
    bad=good
    deallocate(bad%procedures(owner)%args)
    call expect(.not.valid_local_automatic_flat_record_vector(bad,local,owner),'lost finalized membership')
    d=diagnostic_t();call evaluate_constant(bad,width,constant,d)
    call expect(d%code==2,'completed program cannot claim pending constant descriptor')
    d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
    call expect(d%code==2,'completed program missing arguments cannot execute')
    bad%procedures(owner)%first=0
    bad%procedures(owner)%last=0
    bad%procedures(owner)%end_line=0
    bad%procedures(owner)%end_column=0
    bad%procedures(owner)%args=[y]
    d=diagnostic_t();call evaluate_constant(bad,width,constant,d)
    call expect(d%code==2,'allocated formal table must attest membership even before any body')
    deallocate(bad%procedures(owner)%args)
    d=diagnostic_t();call evaluate_constant(bad,width,constant,d)
    call expect(d%code==0.and.constant%tag==ty_integer.and.constant%i==20_int64, &
                'pending declaration can evaluate unrelated constant')
    d=diagnostic_t();call evaluate_constant(bad,root,constant,d)
    call expect(d%code==2,'pending descriptor does not make SIZE(dummy) constant')
    d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
    call expect(d%code==2,'pending classification is not available to normal execution')
    bad%expressions(arg)%parenthesized=.true.
    d=diagnostic_t();call evaluate_constant(bad,width,constant,d)
    call expect(d%code==2,'constant fallback still requires independently bounded descriptor')
    print '(a,i0)','PASS: automatic flat record vector guard checks: ',checks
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
