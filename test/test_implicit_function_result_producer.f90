! SPDX-License-Identifier: MIT
program test_implicit_function_result_producer
    use fortfront_compiler, only: compiler_frontend_result_t,compiler_frontend_options_t, &
        compile_frontend_from_string,INPUT_MODE_STANDARD,OPERATING_MODE_STRICT, &
        query_resolved_type,resolved_type_query_t,TREAL,TINT
    use fortfront_ast, only: function_def_node,call_or_subscript_node
    use frontend_compiler_resolution, only: declaration_binding_t,resolve_name_at_node, &
        resolve_name_in_scope,BINDING_FUNCTION,BINDING_FUNCTION_RESULT,declared_function_result_name
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module kernels'//nl//'implicit none'//nl//'private'//nl//'public::kernel,explicit,header'//nl//'contains'//nl// &
        'elemental function kernel(x)'//nl//'real(8) kernel'//nl//'real(8),intent(in)::x'//nl// &
        'kernel=x+1.0_8'//nl//'end function'//nl// &
        'elemental function explicit(x) result(y)'//nl//'integer(8)::y'//nl//'integer(8),intent(in)::x'//nl// &
        'y=x+1_8'//nl//'end function'//nl// &
        'elemental integer(4) function header(x)'//nl//'integer(4),intent(in)::x'//nl// &
        'header=x+1'//nl//'end function'//nl// &
        'end module'//nl//'program main'//nl//'use kernels,only:kernel,explicit,header'//nl// &
        'implicit none'//nl//'real(8)::r(2),s'//nl//'integer(8)::n'//nl//'integer::h'//nl// &
        's=kernel(1.0_8)'//nl//'r=kernel([1.0_8,2.0_8])'//nl// &
        'n=explicit(9007199254740993_8)'//nl//'h=header(12)'//nl//'end program'//nl
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front
    type(resolved_type_query_t)::q
    type(declaration_binding_t)::binding
    type(function_def_node)::synthetic
    character(:),allocatable::why
    integer::i,f,n(3),known(3),kinds(3),defs(3)
    character(8),parameter::names(3)=['kernel  ','explicit','header  ']
    character(8),parameter::results(3)=['kernel  ','y       ','header  ']

    synthetic%name='fallback'
    if(declared_function_result_name(synthetic)/='fallback')error stop 1
    synthetic%result_variable='   '
    if(declared_function_result_name(synthetic)/='fallback')error stop 2
    synthetic%result_variable='given'
    if(declared_function_result_name(synthetic)/='given')error stop 3

    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    call compile_frontend_from_string(source,front,opts)
    if(.not.front%success())then
        if(allocated(front%error_msg))print '(a)',front%error_msg
        error stop 4
    end if
    n=0;defs=0
    known=[TREAL,TINT,TINT];kinds=[8,8,4]
    do i=1,front%arena%entry_count
        if(.not.front%arena%has_node_at(i))cycle
        select type(node=>front%arena%entries(i)%node)
        type is(function_def_node)
            do f=1,size(names)
                if(node%name/=names(f))cycle
                defs(f)=i
                if(declared_function_result_name(node)/=results(f))error stop 5
                q=query_resolved_type(front%arena,i)
                if(.not.q%found.or.q%type_kind/=known(f).or.q%kind_value/=kinds(f).or.q%rank/=0)error stop 6
                call resolve_name_in_scope(front%arena,i,trim(results(f)),binding,why)
                if(.not.binding%found.or.binding%scope_node_index/=i)error stop 7
                if(f==3)then
                    if(binding%binding_kind/=BINDING_FUNCTION_RESULT.or.binding%declaration_node_index/=i)error stop 8
                end if
            end do
        type is(call_or_subscript_node)
            do f=1,size(names)
                if(node%name/=names(f))cycle
                n(f)=n(f)+1
                q=query_resolved_type(front%arena,i)
                if(.not.q%found.or.q%type_kind/=known(f).or.q%kind_value/=kinds(f))error stop 9
                if(q%rank/=merge(n(f)-1,0,f==1))error stop 10
                call resolve_name_at_node(front%arena,i,trim(names(f)),binding,why)
                if(.not.binding%found.or.binding%binding_kind/=BINDING_FUNCTION.or. &
                    binding%declaration_node_index/=defs(f))error stop 11
            end do
        end select
    end do
    if(any(n/=[2,1,1]).or.any(defs==0))error stop 12
    print '(a)','Implicit function result producer: exact name, kind, rank and binding passed'
end program
