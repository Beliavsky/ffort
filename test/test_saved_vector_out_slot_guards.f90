program saved_vector_out_slot_guards
    use iso_fortran_env, only: int64
    use fi_ir
    implicit none
    type(program_t) :: p
    type(instruction_t) :: ins
    integer :: trial
    allocate(p%procedures(2),p%symbols(2),p%expressions(3))
    p%np=2; p%ns=2; p%ne=3; p%nm=1
    p%procedures(1)%module_id=1
    p%procedures(2)%module_id=1
    p%procedures(2)%is_subroutine=.true.
    p%procedures(2)%args=[2]
    p%symbols(1)=symbol_t(scope=1,typ=ty_real,rank=1,is_saved=.true.,upper_expr=1,upper_bound=3_int64)
    p%expressions(1)=expr_t(scope=1,kind=ex_literal,typ=ty_integer,value=value_t(tag=ty_integer,i=3_int64))
    do trial=1,10
        p%symbols(2)=symbol_t(scope=2,typ=ty_real,is_dummy=.true.,dummy_intent=2)
        p%expressions(2)=expr_t(scope=1,kind=ex_literal,typ=ty_integer,value=value_t(tag=ty_integer,i=2_int64))
        p%expressions(3)=expr_t(scope=1,kind=ex_element,typ=ty_real,symbol=1,left=2)
        ins=instruction_t(op=op_call,scope=1,symbol=2,items=[3])
        select case(trial)
        case(2)
            p%symbols(2)%dummy_intent=3
        case(3)
            p%symbols(2)%is_target=.true.
        case(4)
            p%symbols(2)%is_optional=.true.
        case(5)
            p%expressions(3)%parenthesized=.true.
        case(6)
            p%expressions(3)%kind=ex_section
        case(7)
            p%expressions(2)%scope=2
        case(8)
            p%expressions(3)%left=3
        case(9)
            ins%items=[3,3]
        case(10)
            ins%generic_id=1
        end select
        if(valid_saved_vector_out_slot(p,ins,1).neqv.(trial==1))then
            print *,trial
            stop 1
        end if
    end do
    ! Whole-vector and matrix-column snapshots must keep the source owner,
    ! exact direct child, and original selector shape.
    p%procedures(1)%is_subroutine=.true.
    p%procedures(2)%parent_procedure=1
    do trial=1,12
        p%symbols(1)=symbol_t(scope=1,typ=ty_real,rank=1,is_saved=.true.,upper_expr=1,upper_bound=3_int64)
        p%symbols(2)=symbol_t(scope=2,typ=ty_real,rank=1,is_dummy=.true.,assumed_shape=.true.,dummy_intent=2)
        p%expressions(2)=expr_t(scope=1,kind=ex_literal,typ=ty_integer,value=value_t(tag=ty_integer,i=2_int64))
        p%expressions(3)=expr_t(scope=1,kind=ex_variable,typ=ty_real,rank=1,extent=3_int64,symbol=1)
        ins=instruction_t(op=op_call,scope=1,symbol=2,items=[3])
        if(trial>=7)then
            p%symbols(1)%rank=2
            p%symbols(1)%upper_expr2=2;p%symbols(1)%upper_bound2=2_int64
            p%symbols(2)%dummy_intent=3
            p%expressions(3)%kind=ex_section;p%expressions(3)%left2=2;p%expressions(3)%extent=-1_int64
        end if
        select case(trial)
        case(2)
            p%procedures(2)%parent_procedure=0
        case(3)
            p%expressions(3)%extent=2
        case(4)
            p%expressions(3)%parenthesized=.true.
        case(5)
            p%symbols(2)%is_target=.true.
        case(6)
            p%symbols(2)%is_optional=.true.
        case(8)
            p%expressions(3)%triplet=[.false.,.true.,.false.]
        case(9)
            p%expressions(3)%stride=2
        case(10)
            p%expressions(3)%left2=3
        case(11)
            p%expressions(2)%scope=2
        case(12)
            ins%lexical_block=1
        end select
        if(valid_saved_array_out_slot(p,ins,1).neqv.(trial==1.or.trial==7))then
            print *,trial
            stop 2
        end if
        p%procedures(2)%parent_procedure=1
    end do
    print '(a)','saved OUT native guard: 10 scalar and 12 snapshot cases passed'
end program
