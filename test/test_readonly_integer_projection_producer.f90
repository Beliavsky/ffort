! SPDX-License-Identifier: MIT
program test_readonly_integer_projection_producer
    use fortfront_compiler
    use fortfront_ast, only: identifier_node, binary_op_node
    use ast_nodes_core, only: component_access_node
    use semantic_strict_argument_type_checker_types, only: strict_actual_argument_type
    use type_system_unified, only: mono_type_t
    use type_array_safe, only: safe_extract_array_rank
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type::rec'//nl//'integer::m,y'//nl//'end type'//nl// &
        'contains'//nl//'subroutine send(d,s)'//nl//'type(rec),intent(in)::d(:),s'//nl// &
        'call recv(12*d%m+d%y)'//nl//'call recv(d%y)'//nl//'call scalar(s%y)'//nl//'end subroutine'//nl// &
        'subroutine recv(v)'//nl//'integer,intent(in)::v(:)'//nl//'end subroutine'//nl// &
        'subroutine scalar(v)'//nl//'integer,intent(in)::v'//nl//'end subroutine'//nl//'end module'
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front
    type(resolved_type_query_t)::query
    type(mono_type_t)::actual,base
    integer::i,expected,rank,projected,scalars,binaries
    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    call compile_frontend_from_string(source,front,opts)
    if(.not.front%success())error stop 'producer rejects INTEGER projection association'
    projected=0;scalars=0;binaries=0
    do i=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(i))cycle
        select type(node=>front%arena%entries(i)%node)
        type is(component_access_node)
            if(.not.front%arena%has_node_at(node%base_expr_index))error stop 'missing projection owner'
            select type(owner=>front%arena%entries(node%base_expr_index)%node)
            type is(identifier_node)
                expected=merge(1,0,owner%name=='d')
            class default
                error stop 'unexpected projection owner'
            end select
            query=query_resolved_type(front%arena,i)
            if(.not.query%found.or.query%type_kind/=TINT.or.query%kind_value/=4.or.query%rank/=expected) &
                error stop 'wrong resolved INTEGER field rank or kind'
            actual=strict_actual_argument_type(front%arena,i)
            if(expected==1)then
                call safe_extract_array_rank(actual,rank,base)
                if(rank/=1.or.base%kind/=TINT)error stop 'strict actual rank is not one'
                projected=projected+1
            else
                if(actual%kind/=TINT)error stop 'scalar control does not stay scalar'
                scalars=scalars+1
            end if
        type is(binary_op_node)
            query=query_resolved_type(front%arena,i)
            if(.not.query%found.or.query%type_kind/=TINT.or.query%kind_value/=4.or.query%rank/=1) &
                error stop 'INTEGER arithmetic must retain projected rank'
            binaries=binaries+1
        end select
    end do
    if(projected/=3.or.scalars/=1.or.binaries/=2)error stop 'producer coverage differs'
    print '(a)','PASS: INTEGER projection producer rank and kind'
end program
