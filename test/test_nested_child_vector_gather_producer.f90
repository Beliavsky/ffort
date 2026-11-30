! SPDX-License-Identifier: MIT
program test_nested_child_vector_gather_producer
    use fortfront_compiler
    use ast_nodes_core, only: component_access_node
    use fortfront_ast, only: call_or_subscript_node
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type::inner'//nl//'integer::i'//nl//'end type'//nl// &
        'type::outer'//nl//'type(inner)::v'//nl//'end type'//nl//'contains'//nl// &
        'subroutine gather(a,k,y,s)'//nl//'type(outer),intent(in)::a(:)'//nl// &
        'type(inner),allocatable,intent(out)::y(:)'//nl//'type(inner),intent(out)::s'//nl// &
        'integer,intent(in)::k(:)'//nl//'y=a(k)%v'//nl//'s=a(1)%v'//nl//'end subroutine'//nl//'end module'
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front
    type(resolved_type_query_t)::query,base
    integer::i,vectors,scalars
    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    call compile_frontend_from_string(source,front,opts)
    if(.not.front%success())error stop 'producer rejects nested child vector gather'
    vectors=0;scalars=0
    do i=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(i))cycle
        select type(node=>front%arena%entries(i)%node)
        type is(component_access_node)
            if(node%component_name/='v')cycle
            if(.not.front%arena%has_node_at(node%base_expr_index))error stop 'missing derived selection'
            select type(owner=>front%arena%entries(node%base_expr_index)%node)
            type is(call_or_subscript_node)
                if(.not.owner%is_array_access)error stop 'child owner is not an array access'
            class default
                error stop 'unexpected projection owner'
            end select
            base=query_resolved_type(front%arena,node%base_expr_index)
            query=query_resolved_type(front%arena,i)
            if(.not.query%found.or.query%type_kind/=TDERIVED.or.query%rank/=base%rank.or. &
               query%derived_type_name/='inner'.or..not.query%derived_type_binding%found) &
                error stop 'wrong selected child nominal binding or rank'
            if(query%rank==1)vectors=vectors+1
            if(query%rank==0)scalars=scalars+1
        end select
    end do
    if(vectors/=1.or.scalars/=1)error stop 'gather and scalar control differ'
    print '(a)','PASS: projected selected child nominal type and scalar/vector controls'
end program
