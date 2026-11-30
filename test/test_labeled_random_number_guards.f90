program labeled_random_number_guards
    use fi_ir
    implicit none
    type(program_t) :: p
    integer :: trial
    allocate(p%code(4),p%procedures(1),p%symbols(1),p%expressions(1))
    p%nc=4; p%np=1; p%ns=1; p%ne=1
    p%procedures(1)%first=1
    p%procedures(1)%last=4
    p%procedures(1)%module_id=1
    p%code(1)=instruction_t(op=op_branch,scope=1,line=5,column=5,a=1,target=4)
    p%code(4)=instruction_t(op=op_return,scope=1,line=8,column=5)
    do trial=1,9
        p%symbols(1)=symbol_t(scope=1,typ=ty_real)
        p%expressions(1)=expr_t(scope=1,kind=ex_variable,typ=ty_real,symbol=1)
        p%code(2)=instruction_t(op=op_random_number,scope=1,line=6,column=9,symbol=1,a=1, &
                                statement_label=20,goto_label=.true.)
        p%code(3)=instruction_t(op=op_goto,scope=1,line=7,column=9,a=20,target=2)
        select case(trial)
        case(2)
            p%symbols(1)%is_saved=.true.
        case(3)
            p%symbols(1)%is_dummy=.true.
            p%symbols(1)%dummy_intent=2
        case(4)
            p%expressions(1)%kind=ex_element
        case(5)
            p%expressions(1)%symbol=0
        case(6)
            p%code(2)%err_target=4
        case(7)
            p%code(2)%a=2
        case(8)
            p%code(3)%target=4
        case(9)
            p%code(1)%target=3
        end select
        if(valid_goto_metadata(p).neqv.(trial==1))stop 1
    end do
    print '(a)','labeled RANDOM_NUMBER native guard: 9 cases passed'
end program
