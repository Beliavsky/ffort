! SPDX-License-Identifier: MIT
program test_required_out_record_vector_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type cell'//nl//'integer::year'//nl//'integer::day=14'//nl//'end type'//nl// &
        'contains'//nl//'subroutine stamp(vec,shot)'//nl//'type(cell),intent(out)::vec(-2:)'//nl// &
        'integer,intent(in)::shot'//nl//'integer::i'//nl//'i=-2'//nl// &
        'vec(i)%year=2026'//nl//'vec(i)%day=shot'//nl// &
        "write(*,'(3i5)')size(vec),vec(i)%year,vec(i)%day"//nl// &
        'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:cell,stamp'//nl//'implicit none'//nl// &
        'type(cell),allocatable::primary(:),spare(:)'//nl// &
        'allocate(primary(-1:0))'//nl//'allocate(spare(-1:0))'//nl// &
        'primary(-1)%day=19'//nl//'primary(0)%day=18'//nl// &
        'call stamp(vec=primary,shot=(primary(-1)%day))'//nl// &
        "write(*,'(4i5)')primary(-1)%year,primary(-1)%day,primary(0)%day,lbound(primary,1)"//nl// &
        'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,i,call_pc,root,dummy,spare,first_store,second_store,alt_lower,detached
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser accepts required rank-one record OUT and detached companion')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer agrees on declaration, actual, selector and detached companion')
    call_pc=0;spare=0;first_store=0;second_store=0;alt_lower=0;dummy=0
    do i=1,p%ns
        if(p%symbols(i)%name=='spare')spare=i
        if(valid_required_flat_record_out_dummy(p,i))dummy=i
    end do
    do i=1,p%nc
        if(p%code(i)%op==op_call)call_pc=i
        if(p%code(i)%op/=op_assign)cycle
        if(p%code(i)%symbol==dummy)then
            if(p%code(i)%component==1)first_store=i
            if(p%code(i)%component==2)second_store=i
        else if(p%symbols(p%code(i)%symbol)%name=='i')then
            alt_lower=p%code(i)%a
        end if
    end do
    call expect(min(call_pc,spare,first_store,second_store,alt_lower,dummy)>0,'required source sites found')
    root=p%code(call_pc)%items(1);detached=p%code(call_pc)%items(2)
    call expect(valid_required_flat_record_out_actual(p,root,dummy,0),'exact included OUT argument')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%symbol=spare
        case(2)
            bad%expressions(root)%column=bad%expressions(root)%column+1
        case(3)
            bad%expressions(root)%parenthesized=.true.
        case(4)
            bad%symbols(dummy)%is_optional=.true.
        case(5)
            bad%symbols(dummy)%lower_expr=alt_lower
        case(6)
            bad%code(first_store)%b=bad%code(second_store)%b
        case(7)
            bad%code(first_store)%component=2
        case(8)
            bad%expressions(detached)%parenthesized=.false.
        end select
        if(trial<=2)call expect(valid_required_flat_record_out_actual(bad,root,dummy,0), &
                                'same-type replacement survives structural predicate')
        if(trial==5)call expect(valid_required_flat_record_out_dummy(bad,dummy),'same bound value survives structural predicate')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged declaration, actual grouping/binding or selected field')
    end do
    print '(a)','PASS: eight required rank-one record OUT source mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
