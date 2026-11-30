! SPDX-License-Identifier: MIT
program test_defined_operator_assignment
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fortfront_compiler, only: compiler_frontend_result_t,compiler_frontend_options_t, &
        compile_frontend_from_string,INPUT_MODE_STANDARD,OPERATING_MODE_STRICT
    use fortfront_ast, only: assignment_node,binary_op_node
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::module_text= &
        'module ops'//nl// &
        'implicit none'//nl// &
        'interface operator(.keep.)'//nl// &
        'module procedure keep'//nl// &
        'end interface'//nl// &
        'contains'//nl// &
        'pure logical function keep(l,r) result(outcome)'//nl// &
        'logical,intent(in)::l,r'//nl// &
        'outcome=l.and..not.r'//nl// &
        'end function'//nl// &
        'subroutine assign(a,b,c,x,y)'//nl// &
        'logical,intent(in)::a,b,c'//nl// &
        'logical,intent(out)::x,y'//nl
    character(*),parameter::tail='end subroutine'//nl//'end module'//nl// &
        'program main'//nl//'use ops, only:assign'//nl//'implicit none'//nl// &
        'logical :: x,y'//nl//'call assign(.false.,.false.,.true.,x,y)'//nl// &
        'if (x.or.y) stop 1'//nl//'end program'//nl
    character(*),parameter::source=module_text// &
        'x=a.eqv.b.keep.c'//nl//'y=a.keep.b.eqv.c'//nl//tail
    type(program_t)::p
    type(diagnostic_t)::d
    type(compiler_frontend_result_t)::front
    type(compiler_frontend_options_t)::options
    integer::j,root,e,seen
    options%input_mode=INPUT_MODE_STANDARD;options%operating_mode=OPERATING_MODE_STRICT
    options%standardize=.false.;options%run_semantics=.true.
    call compile_frontend_from_string(source,front,options)
    if(.not.front%success()) error stop 'defined-operator assignment producer failed'
    seen=0
    do j=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(j)) cycle
        select type(node=>front%arena%entries(j)%node)
        type is(assignment_node)
            if(node%line/=14.and.node%line/=15) cycle
            root=node%value_index
            if(.not.front%arena%has_node_at(root)) error stop 'assignment RHS missing'
            select type(op=>front%arena%entries(root)%node)
            type is(binary_op_node)
                if(op%operator/='.keep.') error stop 'defined operator not at root'
                if(node%line==14) then
                    e=op%left_index
                else
                    e=op%right_index
                end if
                if(.not.front%arena%has_node_at(e)) error stop 'EQV operand missing'
                select type(eqv=>front%arena%entries(e)%node)
                type is(binary_op_node)
                    if(eqv%operator/='.eqv.') error stop 'EQV did not bind inside defined operator'
                class default
                    error stop 'EQV expression missing'
                end select
            class default
                error stop 'assignment RHS lost defined operator'
            end select
            seen=seen+1
        end select
    end do
    if(seen/=2) error stop 'block assignment occurrences missing'
    call parse_subset(source,p,d)
    if(d%code/=0) error stop 'defined-operator assignment subset rejected'
    call verify_frontend(source,p,d)
    if(d%code/=0) error stop 'defined-operator assignment adapter rejected'
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%op=='.keep.') then
            p%expressions(j)%op='.fake.'
            exit
        end if
    end do
    if(j>p%ne) error stop 'defined-operator assignment IR missing'
    call verify_frontend(source,p,d)
    if(d%code==0) error stop 'forged source operator accepted'
    call parse_subset(module_text//'x=a=b'//nl//'y=.false.'//nl//tail,p,d)
    if(d%code==0) error stop 'chained assignment accepted'
    print '(a)','PASS: assignment defined-operator precedence and adapter identity'
end program
