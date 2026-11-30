! SPDX-License-Identifier: MIT
program test_input_only_elemental_guards
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),prefix='program p'//nl//'implicit none'//nl, &
        body='contains'//nl//'impure elemental subroutine ann(a,b)'//nl// &
        'integer,intent(in)::a,b'//nl//"print '(i0,1x,i0)',a,b"//nl// &
        'end subroutine'//nl//'end program', &
        source=prefix//'integer::x(2)'//nl//'x=[5,6]'//nl//'call ann(x,28)'//nl//body
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,pc,f,vector,d1,d2,mutation,checks
    checks=0;pc=0;mutation=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'bind')
    call execute_program(p,d)
    call expect(d%code==0,'execute')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    call expect(pc>0,'direct CALL')
    f=p%code(pc)%symbol
    d1=p%procedures(f)%args(1);d2=p%procedures(f)%args(2);vector=p%code(pc)%items(1)
    call expect(valid_input_only_elemental_vector_call(p,f,p%code(pc)%items,0,0),'shared proof admits')
    do mutation=1,13
        bad=p
        select case(mutation)
        case(1);bad%procedures(f)%has_impure_prefix=.false.
        case(2);bad%procedures(f)%has_pure_prefix=.true.
        case(3);bad%procedures(f)%is_pure=.true.
        case(4);bad%procedures(f)%is_recursive=.true.
        case(5);bad%symbols(d1)%is_optional=.true.
        case(6);bad%symbols(d1)%is_target=.true.
        case(7);bad%symbols(d1)%rank=1
        case(8);bad%expressions(vector)%rank=2
        case(9);bad%expressions(vector)%generic_id=1
        case(10);bad%expressions(vector)%scope=f
        case(11);bad%code(pc)%items(2)=0
        case(12);bad%symbols(d2)%dummy_intent=2
        case(13);bad%expressions(vector)%kind=ex_user_call
        end select
        call expect(.not.valid_input_only_elemental_vector_call(bad,f,bad%code(pc)%items,0,0),'malformed shared proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter denies malformed metadata')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime denies malformed metadata')
    end do
    d=diagnostic_t()
    call parse_subset(prefix//'integer::x(0),undef'//nl//'call ann(x,undef)'//nl//body,p,d)
    call expect(d%code==0,'empty parse')
    call execute_program(p,d)
    call expect(d%code==0,'empty skips scalar undef and invokes no body')
    print '(a,i0)','PASS: input-only elemental IR checks: ',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,mutation
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
