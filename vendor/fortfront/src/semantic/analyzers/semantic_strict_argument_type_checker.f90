module semantic_strict_argument_type_checker
    use ast_arena_modern, only: ast_arena_t
    use ast_nodes_core, only: call_or_subscript_node
    use ast_nodes_procedure, only: function_def_node, subroutine_call_node, &
        subroutine_def_node
    use error_handling, only: error_collection_t
    use frontend_compiler_resolution, only: resolve_name_at_node, declaration_binding_t, BINDING_FUNCTION
    use semantic_strict_argument_type_checker_resolution, only: &
        find_function_interface_index, find_subroutine_interface_index
    use semantic_strict_argument_type_checker_validation, only: &
        validate_call_against_interface
    use semantic_elemental_validation, only: is_elemental_prefix
    implicit none
    private

    public :: validate_strict_argument_types_for_function_reference
    public :: validate_strict_argument_types_for_subroutine_call

contains

    subroutine validate_strict_argument_types_for_function_reference(arena, errors, &
            call_node, &
            call_index)
        type(ast_arena_t), intent(inout) :: arena
        type(error_collection_t), intent(inout) :: errors
        type(call_or_subscript_node), intent(in) :: call_node
        integer, intent(in) :: call_index
        integer :: iface_index
        type(declaration_binding_t) :: binding
        character(:), allocatable :: binding_error
        logical :: direct

        if (.not. allocated(call_node%name)) return
        if (len_trim(call_node%name) == 0) return
        if (call_node%base_expr_index /= 0) return

        call find_function_interface_index(arena, call_node%name, call_index, &
            iface_index)
        if (iface_index <= 0) return
        if (.not. allocated(arena%entries(iface_index)%node)) return
        call resolve_name_at_node(arena, call_index, call_node%name, binding, binding_error)
        direct = binding%found .and. binding%binding_kind == BINDING_FUNCTION .and. &
            binding%declaration_node_index == iface_index .and. len_trim(binding_error)==0
        select type (iface => arena%entries(iface_index)%node)
            type is (function_def_node)
            call validate_call_against_interface(arena, errors, call_node%name, &
                call_node%arg_indices, &
                iface%param_indices, &
                iface%body_indices, is_elemental_prefix(iface%prefix_keywords), &
                sequence_arrays=direct .and. .not. is_elemental_prefix(iface%prefix_keywords))
        class default
            return
        end select
    end subroutine validate_strict_argument_types_for_function_reference

    subroutine validate_strict_argument_types_for_subroutine_call(arena, errors, &
            call_node, &
            call_index)
        type(ast_arena_t), intent(inout) :: arena
        type(error_collection_t), intent(inout) :: errors
        type(subroutine_call_node), intent(in) :: call_node
        integer, intent(in) :: call_index
        integer :: iface_index

        if (.not. allocated(call_node%name)) return
        if (len_trim(call_node%name) == 0) return

        call find_subroutine_interface_index(arena, call_node%name, call_index, &
            iface_index)
        if (iface_index <= 0) return
        if (.not. allocated(arena%entries(iface_index)%node)) return
        select type (iface => arena%entries(iface_index)%node)
            type is (subroutine_def_node)
            call validate_call_against_interface(arena, errors, call_node%name, &
                call_node%arg_indices, &
                iface%param_indices, &
                iface%body_indices, is_elemental_prefix(iface%prefix_keywords), &
                sequence_elements=.not. is_elemental_prefix(iface%prefix_keywords))
        class default
            return
        end select
    end subroutine validate_strict_argument_types_for_subroutine_call

end module semantic_strict_argument_type_checker
