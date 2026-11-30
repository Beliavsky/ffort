module semantic_kind_selector_validation
    use ast_arena_modern, only: ast_arena_t
    use ast_nodes_data, only: declaration_node, module_node
    use ast_nodes_misc, only: implicit_statement_node
    use frontend_compiler_resolution, only: find_enclosing_scope, find_host_scope
    use ast_nodes_core, only: call_or_subscript_node
    use error_handling, only: error_collection_t, ERROR_SEMANTIC
    use string_utils_mod, only: to_lower
    use semantic_input_mode, only: INPUT_MODE_STANDARD
    use standardizer_parameter, only: get_standardizer_input_mode
    use frontend_compiler_type_queries, only: resolve_declared_implicit_real_kind
    implicit none
    private
    public :: validate_kind_selectors

contains

    subroutine validate_kind_selectors(arena, errors)
        type(ast_arena_t), intent(in) :: arena
        type(error_collection_t), intent(inout) :: errors
        integer :: i

        do i = 1, arena%size
            if (.not. arena%has_node_at(i)) cycle
            select type (node => arena%entries(i)%node)
            type is (declaration_node)
                call check_kind_selector(arena, node%kind_selector_index, errors)
                if(node%is_inferred.and.allocated(node%type_name))then
                    if(node%type_name=='integer')then
                        if(.not.node%is_array.or.(.not.node%is_parameter.and..not.node%is_allocatable)) &
                            call check_inferred_leading_integer(arena,i,node,errors)
                    else if(node%is_array)then
                        call check_inferred_dimension_kind(arena,i,node,errors)
                    end if
                end if
            end select
        end do
    end subroutine validate_kind_selectors

    subroutine check_inferred_leading_integer(arena,index,decl,errors)
        type(ast_arena_t),intent(in)::arena
        integer,intent(in)::index
        type(declaration_node),intent(in)::decl
        type(error_collection_t),intent(inout)::errors
        integer::owner,parent,j,d
        character(:),allocatable::subject
        if(get_standardizer_input_mode()/=INPUT_MODE_STANDARD)return
        owner=find_enclosing_scope(arena,index)
        parent=find_host_scope(arena,owner)
        if(arena%has_node_at(parent))then
            select type(host=>arena%entries(parent)%node)
            type is(module_node)
                if(.not.allocated(host%declaration_indices))return
                do j=1,size(host%declaration_indices)
                    d=host%declaration_indices(j)
                    if(.not.arena%has_node_at(d))cycle
                    select type(spec=>arena%entries(d)%node)
                    type is(implicit_statement_node)
                        exit
                    end select
                end do
                if(j>size(host%declaration_indices))return
            end select
        end if
        subject='leading bound'
        if(decl%is_array)subject='DIMENSION local'
        call errors%add_error('Inferred INTEGER '//subject//' requires inherited default module typing', &
            code=ERROR_SEMANTIC,component='semantic_kind_selector',line=decl%line,column=decl%column, &
            end_line=decl%line,end_column=decl%column+1)
    end subroutine check_inferred_leading_integer

    subroutine check_inferred_dimension_kind(arena, index, decl, errors)
        type(ast_arena_t),intent(in)::arena
        integer,intent(in)::index
        type(declaration_node),intent(in)::decl
        type(error_collection_t),intent(inout)::errors
        character(len=:),allocatable::text
        integer::n,k
        text=decl%type_name
        n=len(text)
        if(n<7)return
        if(text(:5)/='real('.or.text(n:n)/=')')return
        k=resolve_declared_implicit_real_kind(arena,index,text(6:n-1))
        if(k==4.or.k==8)return
        call errors%add_error('Inferred DIMENSION requires a scoped INTEGER PARAMETER REAL kind of 4 or 8', &
            code=ERROR_SEMANTIC,component='semantic_kind_selector',line=decl%line,column=decl%column, &
            end_line=decl%line,end_column=decl%column+1)
    end subroutine check_inferred_dimension_kind

    subroutine check_kind_selector(arena, selector_index, errors)
        type(ast_arena_t), intent(in) :: arena
        integer, intent(in) :: selector_index
        type(error_collection_t), intent(inout) :: errors

        ! A kind selector is a scalar integer constant expression. Intrinsics
        ! generally require arguments. SELECTED_REAL_KIND is the exception:
        ! since Fortran 2008 its P, R and RADIX arguments may all be absent.
        ! Other empty calls cannot be parameter-array elements or valid inquiries.
        ! Calls inside inquiry arguments are deliberately not traversed: their
        ! types can be inquired about without evaluating their values.
        if (.not. arena%has_node_at(selector_index)) return
        select type (node => arena%entries(selector_index)%node)
        type is (call_or_subscript_node)
            if (allocated(node%arg_indices)) then
                if (size(node%arg_indices) /= 0) return
            end if
            if (.not. allocated(node%name)) return
            if (to_lower(node%name) == "selected_real_kind") return
            call errors%add_error( &
                "Zero-argument function '"//node%name// &
                "' is not permitted in a constant kind selector", &
                code=ERROR_SEMANTIC, component="semantic_kind_selector", &
                line=node%line, column=node%column, end_line=node%line, &
                end_column=node%column + len_trim(node%name))
        end select
    end subroutine check_kind_selector

end module semantic_kind_selector_validation
