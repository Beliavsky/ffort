! SPDX-License-Identifier: MIT
program test_nested_child_elemental_projection_producer
    use fortfront_compiler
    use ast_nodes_core, only: component_access_node
    use fortfront_ast, only: identifier_node
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type::inner'//nl//'integer::i'//nl//'end type'//nl// &
        'type::outer'//nl//'type(inner)::v'//nl//'end type'//nl//'contains'//nl// &
        'elemental integer function key(x)'//nl//'type(inner),intent(in)::x'//nl//'key=x%i'//nl//'end function'//nl// &
        'subroutine gather(a,s)'//nl//'type(outer),intent(in)::a(:),s'//nl// &
        'call recv(key(a%v))'//nl//'call scalar(key(s%v))'//nl//'end subroutine'//nl// &
        'subroutine recv(v)'//nl//'integer,intent(in)::v(:)'//nl//'end subroutine'//nl// &
        'subroutine scalar(v)'//nl//'integer,intent(in)::v'//nl//'end subroutine'//nl//'end module'
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front
    type(resolved_type_query_t)::query
    integer::i,expected,count
    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    call compile_frontend_from_string(source,front,opts)
    if(.not.front%success())error stop 'producer rejects resolved nested projection'
    count=0
    do i=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(i))cycle
        select type(node=>front%arena%entries(i)%node)
        type is(component_access_node)
            if(node%component_name/='v')cycle
            if(.not.front%arena%has_node_at(node%base_expr_index))error stop 'missing derived owner'
            select type(owner=>front%arena%entries(node%base_expr_index)%node)
            type is(identifier_node)
                expected=merge(1,0,owner%name=='a')
            class default
                error stop 'unexpected projection owner'
            end select
            query=query_resolved_type(front%arena,i)
            if(.not.query%found.or.query%type_kind/=TDERIVED.or.query%rank/=expected.or. &
               query%derived_type_name/='inner'.or..not.query%derived_type_binding%found) &
                error stop 'wrong value rank or nominal type identity'
            count=count+1
        end select
    end do
    if(count/=2)error stop 'producer coverage differs'
    print '(a)','PASS: projected nominal derived type and scalar/rank-one controls'
end program
