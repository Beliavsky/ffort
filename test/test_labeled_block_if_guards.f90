program labeled_block_if_guards
    use fi_ir
    implicit none
    type(program_t) :: p
    integer :: trial
    allocate(p%code(6), p%procedures(1), p%symbols(1), p%expressions(1))
    p%nc=6; p%np=1; p%ns=1; p%ne=1
    p%procedures(1)%first=1; p%procedures(1)%last=6; p%procedures(1)%module_id=1
    p%code(1)=instruction_t(op=op_branch,scope=1,line=5,column=5,a=1,target=6)
    p%code(6)=instruction_t(op=op_return,scope=1,line=10,column=5)
    do trial=1,8
        p%expressions(1)=expr_t(scope=1,kind=ex_literal,typ=ty_logical)
        p%code(2)=instruction_t(op=op_branch,scope=1,line=6,column=9,a=1,target=5, &
                                statement_label=100,goto_label=.true.)
        p%code(3)=instruction_t(op=op_assign,scope=1,line=7,column=12,a=1,symbol=1)
        p%code(4)=instruction_t(op=op_goto,scope=1,line=8,column=12,a=100,target=2)
        p%code(5)=instruction_t(op=op_return,scope=1,line=9,column=9)
        select case(trial)
        case(2)
            p%code(5)=p%code(4);p%code(5)%line=9;p%code(4)=p%code(3);p%code(4)%line=8
        case(3)
            p%code(3)=instruction_t(op=op_branch,scope=1,line=7,column=12,a=1,target=5)
        case(4)
            p%code(4)%target=3
        case(5)
            p%code(3)%line=6
        case(6)
            p%expressions(1)%typ=ty_integer
        case(7)
            p%code(3)=instruction_t(op=op_jump,scope=1,line=7,column=12,target=6)
        case(8)
            p%code(4)%line=6
        end select
        if(valid_goto_metadata(p).neqv.(trial==1))then
            print *,trial
            stop 1
        end if
    end do
    print '(a)','labeled block IF native guard: 8 cases passed'
end program
