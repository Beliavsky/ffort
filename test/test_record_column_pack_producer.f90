! SPDX-License-Identifier: MIT
program test_record_column_pack_producer
    use fortfront_compiler
    use fortfront_ast, only: call_or_subscript_node
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type::cell'//nl//'integer::i'//nl//'end type'//nl// &
        'contains'//nl//'subroutine pick(a,b,mask,j,x,y)'//nl// &
        'type(cell),intent(in)::a(:,:)'//nl//'integer,intent(in)::b(:,:)'//nl// &
        'logical,intent(in)::mask(:,:)'//nl//'integer,intent(in)::j'//nl// &
        'type(cell),allocatable,intent(out)::x(:)'//nl//'integer,allocatable,intent(out)::y(:)'//nl// &
        'x=pack(a(:,j),mask(:,j))'//nl//'y=pack(b(:,j),mask(:,j))'//nl//'end subroutine'//nl//'end module'
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front
    type(resolved_type_query_t)::query,base
    integer::i,derived,primitive
    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    call compile_frontend_from_string(source,front,opts)
    if(.not.front%success())error stop 'producer rejects the two PACK assignments'
    derived=0;primitive=0
    do i=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(i))cycle
        select type(node=>front%arena%entries(i)%node)
        type is(call_or_subscript_node)
            if(.not.allocated(node%name))cycle
            if(node%name/='pack')cycle
            if(.not.allocated(node%arg_indices))error stop 'missing PACK ARRAY'
            base=query_resolved_type(front%arena,node%arg_indices(1))
            query=query_resolved_type(front%arena,i)
            if(.not.query%found.or.query%rank/=1.or.query%type_kind/=base%type_kind)error stop 'PACK rank/type differs'
            if(base%type_kind==TDERIVED)then
                if(query%derived_type_name/='cell'.or..not.query%derived_type_binding%found)error stop 'PACK nominal differs'
                if(query%derived_type_binding%declaration_node_index/=base%derived_type_binding%declaration_node_index) &
                    error stop 'PACK lost original nominal declaration'
                derived=derived+1
            else if(base%type_kind==TINT)then
                if(query%kind_value/=4.or.base%kind_value/=4)error stop 'primitive PACK kind differs'
                primitive=primitive+1
            end if
        end select
    end do
    if(derived/=1.or.primitive/=1)error stop 'missing PACK controls'
    print '(a)','PASS: PACK retained derived binding and primitive control'
end program
