module semantic_explicit_interface_checker
    use ast_arena_modern, only: ast_arena_t
    use ast_base, only: LITERAL_INTEGER
    use ast_nodes_core, only: assignment_node, call_or_subscript_node, program_node, identifier_node, &
        literal_node, binary_op_node
    use ast_nodes_bounds, only: range_expression_node, array_bounds_node
    use ast_nodes_data, only: declaration_node, module_node, submodule_node, &
        multi_unit_container_node, parameter_declaration_node
    use ast_nodes_misc, only: contains_node, interface_block_node, &
        module_procedure_node, use_statement_node
    use ast_nodes_procedure, only: function_def_node, subroutine_call_node, &
        subroutine_def_node
    use error_handling, only: ERROR_SEMANTIC, create_error_result, &
        error_collection_t
    use identifier_table, only: identifier_table_t, identifier_table_find, &
        identifier_table_intern, &
        identifier_table_init, &
        identifier_table_reset, identifier_id_kind
    use intrinsic_registry, only: is_intrinsic_function, is_intrinsic_subroutine
    use frontend_compiler_resolution, only: declaration_binding_t, resolve_name_at_node, &
        BINDING_DERIVED_TYPE, BINDING_GENERIC_INTERFACE, BINDING_INTRINSIC_ARRAY, &
        BINDING_INTRINSIC_PROCEDURE, BINDING_DECLARATION, BINDING_STATEMENT_FUNCTION, ASSOCIATION_DIRECT
    use scope_manager, only: scope_stack_t
    use string_utils_mod, only: to_lower
    use type_system_unified, only: TARRAY, mono_type_t, poly_type_t
    implicit none
    private

    ! Guard against malformed parent chains.
    integer, parameter :: MAX_SCOPE_WALK = 64
    integer, parameter :: MAX_POSITIONAL_ACTUALS = 128

    public :: validate_explicit_interface_for_function_reference
    public :: validate_explicit_interface_for_subroutine_call
    public :: validate_whole_file_explicit_interface
    public :: build_explicit_interface_name_cache
    public :: is_part_reference
    public :: interface_declares_subroutine

contains

    ! F2018 15.4.2.2: a procedure reference requires an explicit interface when
    ! the procedure has a dummy argument with the ALLOCATABLE, ASYNCHRONOUS,
    ! OPTIONAL, POINTER, TARGET, VALUE or VOLATILE attribute, or an
    ! assumed-shape dummy. When such a procedure is an external subprogram of
    ! the same file, the reference can be checked here.
    ! gfortran.dg/whole_file_16.f90 and volatile14.f90 are the reference cases.
    ! Issue #2883.
    ! `standard_input` is false for lazy Fortran, whose standardizer moves an
    ! external subprogram into the main program before the result is compiled,
    ! so the requirement does not apply to the source as written.
    subroutine validate_whole_file_explicit_interface(arena, errors, &
            standard_input)
        type(ast_arena_t), intent(in) :: arena
        type(error_collection_t), intent(inout) :: errors
        logical, intent(in) :: standard_input

        type(identifier_table_t) :: required
        type(identifier_table_t) :: elemental_required
        integer :: i

        if (.not. standard_input) return
        call identifier_table_init(required)
        call identifier_table_init(elemental_required)
        do i = 1, arena%size
            if (.not. arena%has_node_at(i)) cycle
            select type (node => arena%entries(i)%node)
                type is (multi_unit_container_node)
                call collect_interface_requiring_units(arena, node%body_indices, &
                    required, elemental_required)
            class default
                cycle
            end select
        end do
        if (required%count == 0 .and. elemental_required%count == 0) return

        do i = 1, arena%size
            if (.not. arena%has_node_at(i)) cycle
            select type (node => arena%entries(i)%node)
                type is (subroutine_call_node)
                call check_call_needs_interface(arena, errors, required, &
                    node%name, i)
                call check_call_needs_elemental_interface(arena, errors, &
                    elemental_required, node%name, i)
                type is (call_or_subscript_node)
                ! A call written in an expression, `arr = square(arr)`, is a
                ! call_or_subscript_node, not a subroutine_call_node, so the
                ! ELEMENTAL/PURE requirement has to be checked here as well or
                ! the reference is never seen (#1351).
                if (node%is_intrinsic) cycle
                if (node%is_array_access) cycle
                call check_call_needs_interface(arena, errors, required, &
                    node%name, i)
                call check_call_needs_elemental_interface(arena, errors, &
                    elemental_required, node%name, i)
            class default
                cycle
            end select
        end do
    end subroutine validate_whole_file_explicit_interface

    ! External subprograms of this file whose interface must be explicit.
    subroutine collect_interface_requiring_units(arena, body_indices, required, &
            elemental_required)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: body_indices(:)
        type(identifier_table_t), intent(inout) :: required
        type(identifier_table_t), intent(inout) :: elemental_required

        integer :: i

        if (.not. allocated(body_indices)) return
        do i = 1, size(body_indices)
            if (.not. arena%has_node_at(body_indices(i))) cycle
            select type (unit => arena%entries(body_indices(i))%node)
                type is (subroutine_def_node)
                if (prefix_requires_explicit_interface(unit%prefix_keywords)) &
                    call cache_allocated_name(unit%name, elemental_required)
                if (.not. procedure_requires_explicit_interface(arena, &
                    unit%param_indices, unit%body_indices)) cycle
                call cache_allocated_name(unit%name, required)
                type is (function_def_node)
                if (prefix_requires_explicit_interface(unit%prefix_keywords)) &
                    call cache_allocated_name(unit%name, elemental_required)
                if (.not. procedure_requires_explicit_interface(arena, &
                    unit%param_indices, unit%body_indices)) cycle
                call cache_allocated_name(unit%name, required)
            class default
                cycle
            end select
        end do
    end subroutine collect_interface_requiring_units

    ! F2018 15.4.2.1: a reference to an external subprogram that is defined
    ! ELEMENTAL requires an explicit interface. An EXTERNAL declaration is an
    ! implicit interface and does not satisfy it, which is what makes
    ! `real, external :: square` plus `square(array)` invalid - gfortran
    ! rejects it and ffc accepted it silently (#1351).
    !
    ! PURE is deliberately NOT included. gfortran does not demand an explicit
    ! interface to call a pure external subprogram, and guessing that it does
    ! would invent rejections the reference compiler does not make: the same
    ! file that errors on the elemental `square` calls the pure `compute`
    ! without complaint.
    logical function prefix_requires_explicit_interface(prefix_keywords) &
            result(requires)
        character(len=16), allocatable, intent(in) :: prefix_keywords(:)

        integer :: i

        requires = .false.
        if (.not. allocated(prefix_keywords)) return
        do i = 1, size(prefix_keywords)
            if (to_lower(trim(prefix_keywords(i))) == 'elemental') then
                requires = .true.
                return
            end if
        end do
    end function prefix_requires_explicit_interface

    ! True when a dummy argument carries an attribute or shape that forces the
    ! interface of the procedure to be explicit.
    logical function procedure_requires_explicit_interface(arena, param_indices, &
            body_indices) result(requires)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: param_indices(:)
        integer, allocatable, intent(in) :: body_indices(:)

        integer :: i

        requires = .false.
        if (.not. allocated(param_indices)) return
        if (.not. allocated(body_indices)) return

        do i = 1, size(body_indices)
            if (.not. arena%has_node_at(body_indices(i))) cycle
            select type (decl => arena%entries(body_indices(i))%node)
                type is (declaration_node)
                if (.not. declaration_names_a_dummy(arena, param_indices, decl)) &
                    cycle
                if (declaration_forces_explicit_interface(arena, decl)) then
                    requires = .true.
                    return
                end if
            class default
                cycle
            end select
        end do
    end function procedure_requires_explicit_interface

    logical function declaration_names_a_dummy(arena, param_indices, decl) &
            result(is_dummy)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: param_indices(:)
        type(declaration_node), intent(in) :: decl

        integer :: i

        is_dummy = .false.
        if (.not. allocated(decl%var_name)) return
        do i = 1, size(param_indices)
            if (.not. arena%has_node_at(param_indices(i))) cycle
            select type (param => arena%entries(param_indices(i))%node)
                type is (parameter_declaration_node)
                if (.not. allocated(param%name)) cycle
                if (to_lower(trim(param%name)) /= to_lower(trim(decl%var_name))) &
                    cycle
                is_dummy = .true.
                return
            class default
                cycle
            end select
        end do
    end function declaration_names_a_dummy

    logical function declaration_forces_explicit_interface(arena, decl) &
            result(forces)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl

        integer :: i

        forces = decl%is_allocatable .or. decl%is_pointer
        if (forces) return
        forces = decl%is_optional .or. decl%is_target
        if (forces) return
        forces = decl%is_value .or. decl%is_volatile .or. decl%is_asynchronous
        if (forces) return

        if (.not. decl%is_array) return
        if (.not. allocated(decl%dimension_indices)) return
        do i = 1, size(decl%dimension_indices)
            if (.not. arena%has_node_at(decl%dimension_indices(i))) cycle
            select type (bound => arena%entries(decl%dimension_indices(i))%node)
                type is (range_expression_node)
                if (bound%start_index > 0) cycle
                if (bound%end_index > 0) cycle
                forces = .true.
                return
            class default
                cycle
            end select
        end do
    end function declaration_forces_explicit_interface

    ! Report a call whose target needs an explicit interface that is not
    ! visible in any enclosing scoping unit of the call.
    subroutine check_call_needs_interface(arena, errors, required, name, &
            expr_index)
        type(ast_arena_t), intent(in) :: arena
        type(error_collection_t), intent(inout) :: errors
        type(identifier_table_t), intent(in) :: required
        character(len=:), allocatable, intent(in) :: name
        integer, intent(in) :: expr_index

        character(len=:), allocatable :: proc_name
        integer :: scope_index
        integer :: steps

        if (.not. allocated(name)) return
        if (len_trim(name) == 0) return
        proc_name = to_lower(trim(name))
        if (is_part_reference(proc_name)) return
        if (identifier_table_find(required, proc_name) <= 0) return

        scope_index = expr_index
        do steps = 1, MAX_SCOPE_WALK
            scope_index = enclosing_scope_index(arena, scope_index)
            if (scope_index <= 0) exit
            if (scope_declares_name(arena, scope_index, proc_name)) return
        end do

        call errors%add_result(create_error_result( &
            "Explicit interface required for '"//trim(name)// &
            "': the procedure has a dummy argument whose attributes or shape "// &
            "make an explicit interface mandatory", ERROR_SEMANTIC, &
            component="semantic_analyzer", &
            context="explicit_interface_requirement", &
            suggestion="Add an interface block for the procedure, or move it "// &
            "into a module", &
            line=arena%entries(expr_index)%node%line, &
            column=arena%entries(expr_index)%node%column, &
            end_line=arena%entries(expr_index)%node%line, &
            end_column=arena%entries(expr_index)%node%column + 1))
    end subroutine check_call_needs_interface

    ! Whether one scoping unit provides an explicit interface for the name,
    ! either through an interface block or by being the procedure itself.
    ! Index of the nearest enclosing scoping unit, or 0 when there is none.
    integer function enclosing_scope_index(arena, from_index) result(scope_index)
        type(ast_arena_t), intent(in) :: arena
        integer, intent(in) :: from_index

        integer :: current
        integer :: steps

        scope_index = 0
        current = from_index
        do steps = 1, MAX_SCOPE_WALK
            if (current <= 0 .or. current > arena%size) return
            current = arena%entries(current)%parent_index
            if (current <= 0 .or. current > arena%size) return
            if (.not. arena%has_node_at(current)) cycle
            select type (node => arena%entries(current)%node)
                type is (program_node)
                scope_index = current
                return
                type is (module_node)
                scope_index = current
                return
                type is (submodule_node)
                scope_index = current
                return
                type is (function_def_node)
                scope_index = current
                return
                type is (subroutine_def_node)
                scope_index = current
                return
            class default
                cycle
            end select
        end do
    end function enclosing_scope_index

    logical function names_match(node_name, lowered_name) result(matches)
        character(len=:), allocatable, intent(in) :: node_name
        character(len=*), intent(in) :: lowered_name

        matches = .false.
        if (.not. allocated(node_name)) return
        if (len_trim(node_name) == 0) return
        matches = to_lower(trim(node_name)) == lowered_name
    end function names_match

    ! Whether an interface block declares a procedure of this name.
    logical function interface_declares_subroutine(arena, block, name) &
            result(found)
        type(ast_arena_t), intent(in) :: arena
        type(interface_block_node), intent(in) :: block
        character(len=*), intent(in) :: name

        integer :: i
        integer :: j

        found = .false.
        if (.not. allocated(block%procedure_indices)) return

        do i = 1, size(block%procedure_indices)
            if (.not. arena%has_node_at(block%procedure_indices(i))) cycle
            select type (proc => arena%entries(block%procedure_indices(i))%node)
                type is (subroutine_def_node)
                if (names_match(proc%name, name)) then
                    found = .true.
                    return
                end if
                type is (function_def_node)
                if (names_match(proc%name, name)) then
                    found = .true.
                    return
                end if
                type is (module_procedure_node)
                if (.not. allocated(proc%procedure_names)) cycle
                do j = 1, size(proc%procedure_names)
                    if (to_lower(trim(proc%procedure_names(j)%s)) == name) then
                        found = .true.
                        return
                    end if
                end do
            class default
                cycle
            end select
        end do
    end function interface_declares_subroutine

    ! Report a call to an ELEMENTAL or PURE external subprogram that has no
    ! explicit interface in any enclosing scope (#1351). Kept apart from the
    ! dummy-attribute check so the diagnostic names the real reason, the way
    ! gfortran does, instead of blaming a dummy argument.
    subroutine check_call_needs_elemental_interface(arena, errors, required, &
            name, expr_index)
        type(ast_arena_t), intent(in) :: arena
        type(error_collection_t), intent(inout) :: errors
        type(identifier_table_t), intent(in) :: required
        character(len=:), allocatable, intent(in) :: name
        integer, intent(in) :: expr_index

        character(len=:), allocatable :: proc_name
        integer :: scope_index
        integer :: steps

        if (.not. allocated(name)) return
        if (len_trim(name) == 0) return
        proc_name = to_lower(trim(name))
        if (is_part_reference(proc_name)) return
        if (identifier_table_find(required, proc_name) <= 0) return

        scope_index = expr_index
        do steps = 1, MAX_SCOPE_WALK
            scope_index = enclosing_scope_index(arena, scope_index)
            if (scope_index <= 0) exit
            if (scope_declares_name(arena, scope_index, proc_name)) return
        end do

        call errors%add_result(create_error_result( &
            "Explicit interface required for '"//trim(name)// &
            "': elemental procedure", ERROR_SEMANTIC, &
            component="semantic_analyzer", &
            context="explicit_interface_requirement", &
            suggestion="Reference the defining module with USE, or add an "// &
            "interface block; an EXTERNAL declaration is an implicit interface "// &
            "and does not convey ELEMENTAL", &
            line=arena%entries(expr_index)%node%line, &
            column=arena%entries(expr_index)%node%column, &
            end_line=arena%entries(expr_index)%node%line, &
            end_column=arena%entries(expr_index)%node%column + 1))
    end subroutine check_call_needs_elemental_interface

    logical function scope_declares_name(arena, scope_index, name) result(found)
        type(ast_arena_t), intent(in) :: arena
        integer, intent(in) :: scope_index
        character(len=*), intent(in) :: name

        found = .false.
        if (.not. arena%has_node_at(scope_index)) return
        select type (scope => arena%entries(scope_index)%node)
            type is (module_node)
            found = indices_declare_name(arena, scope%declaration_indices, name)
            if (found) return
            found = used_module_declares_name(arena, scope%declaration_indices, &
                name)
            if (found) return
            found = indices_declare_name(arena, scope%procedure_indices, name)
            if (found) return
            found = used_module_declares_name(arena, scope%procedure_indices, name)
            type is (program_node)
            found = indices_declare_name(arena, scope%body_indices, name)
            if (found) return
            found = used_module_declares_name(arena, scope%body_indices, name)
            type is (function_def_node)
            found = names_match(scope%name, name)
            if (found) return
            found = indices_declare_name(arena, scope%body_indices, name)
            if (found) return
            found = used_module_declares_name(arena, scope%body_indices, name)
            type is (subroutine_def_node)
            found = names_match(scope%name, name)
            if (found) return
            found = indices_declare_name(arena, scope%body_indices, name)
            if (found) return
            found = used_module_declares_name(arena, scope%body_indices, name)
        class default
            found = .false.
        end select
    end function scope_declares_name

    ! A USE statement makes an interface block in the referenced module
    ! visible in the importing scope. The whole-file explicit-interface check
    ! runs independently of the normal name resolver, so account for this
    ! visibility here as well (notably USE-associated LAPACK-style interfaces).
    logical function used_module_declares_name(arena, indices, name) result(found)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: indices(:)
        character(len=*), intent(in) :: name

        integer :: i, j
        integer :: module_index
        logical :: selected

        found = .false.
        if (.not. allocated(indices)) return
        do i = 1, size(indices)
            if (.not. arena%has_node_at(indices(i))) cycle
            select type (use_stmt => arena%entries(indices(i))%node)
                type is (use_statement_node)
                if (.not. allocated(use_stmt%module_name)) cycle
                if (use_stmt%has_only) then
                    ! Recognize only the exact unrenamed occurrence here;
                    ! another ONLY name or a rename does not expose it.
                    if (.not. allocated(use_stmt%only_list)) cycle
                    selected = .false.
                    do j = 1, size(use_stmt%only_list)
                        if (.not. allocated(use_stmt%only_list(j)%s)) cycle
                        if (names_match(use_stmt%only_list(j)%s, name)) selected = .true.
                    end do
                    if (.not. selected) cycle
                end if
                do module_index = 1, arena%size
                    if (.not. arena%has_node_at(module_index)) cycle
                    select type (module => arena%entries(module_index)%node)
                        type is (module_node)
                        if (.not. names_match(module%name, &
                            to_lower(trim(use_stmt%module_name)))) cycle
                        found = indices_declare_name(arena, &
                            module%declaration_indices, name)
                        if (found) return
                        found = indices_declare_name(arena, &
                            module%procedure_indices, name)
                        if (found) return
                    class default
                        cycle
                    end select
                end do
            class default
                cycle
            end select
        end do
    end function used_module_declares_name

    logical function indices_declare_name(arena, indices, name) result(found)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: indices(:)
        character(len=*), intent(in) :: name

        integer :: i

        found = .false.
        if (.not. allocated(indices)) return
        do i = 1, size(indices)
            if (.not. arena%has_node_at(indices(i))) cycle
            select type (node => arena%entries(indices(i))%node)
                type is (interface_block_node)
                found = interface_declares_subroutine(arena, node, name)
                if (found) return
                type is (function_def_node)
                found = names_match(node%name, name)
                if (found) return
                type is (subroutine_def_node)
                found = names_match(node%name, name)
                if (found) return
            class default
                cycle
            end select
        end do
    end function indices_declare_name

    ! True when the stored call designator is a part reference rather than a
    ! bare procedure name: a type-bound call (`b%show`), a coindexed call
    ! (`x[1]%c%sub`), or an array-element base (`arr(i)%sub`).  Such a call
    ! names a binding of a declared type, so name-based lookup of the stored
    ! text against declarations of the enclosing scope is meaningless.
    logical function is_part_reference(designator) result(is_part)
        character(len=*), intent(in) :: designator

        is_part = index(designator, '%') > 0
        if (is_part) return
        is_part = index(designator, '[') > 0
        if (is_part) return
        is_part = index(designator, '(') > 0
    end function is_part_reference

    subroutine validate_explicit_interface_for_function_reference(arena, scopes, &
            cache, errors, &
            expr, expr_index)
        type(ast_arena_t), intent(in) :: arena
        type(scope_stack_t), intent(inout) :: scopes
        type(identifier_table_t), intent(in) :: cache
        type(error_collection_t), intent(inout) :: errors
        type(call_or_subscript_node), intent(in) :: expr
        integer, intent(in) :: expr_index

        character(len=:), allocatable :: proc_name, binding_error
        type(declaration_binding_t) :: binding

        if (.not. allocated(expr%name)) return
        if (len_trim(expr%name) == 0) return
        if (expr%base_expr_index /= 0) return

        proc_name = to_lower(trim(expr%name))
        if (is_intrinsic_function(proc_name)) return
        ! A visible derived type designates a structure constructor, not an
        ! external function requiring a procedure interface.
        call resolve_name_at_node(arena, expr_index, proc_name, binding, binding_error)
        if (binding%found .and. binding%binding_kind == BINDING_DERIVED_TYPE) return
        if (binding%found .and. binding%binding_kind == BINDING_STATEMENT_FUNCTION) return
        ! A scoped ISO_FORTRAN_ENV INTEGER_KINDS import is array data even
        ! though no declaration node exists in the source arena.
        if (binding%found .and. (binding%binding_kind == BINDING_INTRINSIC_ARRAY .or. &
            binding%binding_kind == BINDING_INTRINSIC_PROCEDURE)) return
        ! A visible named generic supplies an explicit interface through its
        ! specific procedures. Resolve the scoped interface, not a global name
        ! cache, so PRIVATE and USE ONLY exclusions cannot leak a generic.
        if (binding%found .and. binding%binding_kind == BINDING_GENERIC_INTERFACE) return
        ! The semantic scope table can omit USE-associated PARAMETER arrays.
        ! Resolve the actual declaration rather than treating a(name) as an
        ! external function, or accepting a same-named inaccessible array.
        if (binding%found) then
            if (arena%has_node_at(binding%declaration_node_index)) then
                select type (decl => arena%entries(binding%declaration_node_index)%node)
                type is (declaration_node)
                    if (decl%is_array) return
                end select
            end if
        end if
        if (is_known_array_reference(scopes, proc_name)) return
        if (has_explicit_interface_in_cache(cache, proc_name)) return

        if (binding%found .and. len_trim(binding_error) == 0) then
            if (known_positional_typed_external_function(arena, expr_index, &
                    expr, proc_name, binding)) return
        end if
        call emit_missing_explicit_interface(errors, expr%name, expr%line, &
            expr%column)
    end subroutine validate_explicit_interface_for_function_reference

    logical function known_positional_typed_external_function(arena, idx, &
            expr, name, binding) result(ok)
        type(ast_arena_t), intent(in) :: arena
        integer, intent(in) :: idx
        type(call_or_subscript_node), intent(in) :: expr
        character(*), intent(in) :: name
        type(declaration_binding_t), intent(in) :: binding
        integer :: caller, root, nargs, i, child, candidate, caller_count, paren
        logical :: scoped
        character(:), allocatable :: ty

        ok = .false.
        caller = enclosing_scope_index(arena, idx)
        if (.not. arena%has_node_at(caller)) return
        if (binding%scope_node_index /= caller .or. &
            binding%association /= ASSOCIATION_DIRECT .or. &
            binding%binding_kind /= BINDING_DECLARATION) return
        select type (scope => arena%entries(caller)%node)
        type is (program_node)
            scoped = .false.
        type is (function_def_node)
            scoped = .true.
        type is (subroutine_def_node)
            scoped = .true.
        class default
            return
        end select

        child = binding%declaration_node_index
        if (.not. arena%has_node_at(child)) return
        if (arena%entries(child)%parent_index /= caller) return
        select type (decl => arena%entries(child)%node)
        type is (declaration_node)
            if (.not. scoped .and. .not. decl%is_external) return
            if (decl%is_array .or. decl%is_inferred .or. &
                decl%is_pointer .or. decl%is_target .or. decl%is_save .or. decl%is_optional .or. &
                decl%is_allocatable .or. decl%is_value .or. decl%has_initializer .or. &
                decl%is_volatile .or. decl%is_asynchronous .or. decl%is_contiguous .or. &
                decl%is_bind_c .or. decl%is_unsigned .or. decl%is_protected .or. &
                decl%has_intent .or. decl%is_parameter) return
            if (scoped) then
                ! In a standalone procedure, a caller-local bare numeric
                ! declaration can type a bundled function's implicit
                ! interface. The interpreter independently checks kinds,
                ! exact formal identity and read-only argument effects.
                if (.not. allocated(decl%type_name)) return
                ty = to_lower(trim(decl%type_name))
                paren = index(ty, '(')
                if (paren > 0) ty = trim(ty(:paren-1))
                if (ty /= 'integer' .and. ty /= 'real' .and. ty /= 'logical') return
            end if
            if (.not. simple_external_primitive_type(decl)) then
                if (.not. simple_external_complex8_result(arena,decl).and. &
                    .not. simple_external_character_one_result(decl)) return
            end if
        class default
            return
        end select

        root = arena%entries(caller)%parent_index
        if (.not. arena%has_node_at(root)) return
        if (arena%entries(root)%parent_index /= 0) return
        if (expr%is_array_access) return
        nargs = 0
        if (allocated(expr%arg_indices)) then
            nargs = size(expr%arg_indices)
            if (nargs > MAX_POSITIONAL_ACTUALS) return
            do i = 1, nargs
                child = expr%arg_indices(i)
                if (.not. arena%has_node_at(child)) return
                select type (arg => arena%entries(child)%node)
                type is (assignment_node)
                    return
                end select
            end do
        end if

        candidate = 0
        caller_count = 0
        select type (container => arena%entries(root)%node)
        type is (multi_unit_container_node)
            if (.not. allocated(container%body_indices)) return
            if (size(container%body_indices) > 2073) return
            do i = 1, size(container%body_indices)
                child = container%body_indices(i)
                if (.not. arena%has_node_at(child)) cycle
                if (arena%entries(child)%parent_index /= root) cycle
                if (child == caller) caller_count = caller_count + 1
                select type (unit => arena%entries(child)%node)
                type is (function_def_node)
                    if (.not. names_match(unit%name, name)) cycle
                    if (candidate /= 0) return
                    candidate = child
                type is (subroutine_def_node)
                    if (names_match(unit%name, name)) return
                type is (module_node)
                    if (names_match(unit%name, name)) return
                type is (program_node)
                    if (names_match(unit%name, name)) return
                end select
            end do
        class default
            return
        end select

        if (candidate == 0 .or. caller_count /= 1) return
        select type (unit => arena%entries(candidate)%node)
        type is (function_def_node)
            if (unit%is_recursive .or. has_prefix_or_binding(unit%prefix_keywords,unit%bind_c_clause)) return
            ok = simple_external_formals(arena,unit%param_indices,unit%body_indices,nargs,.true.)
        end select
    end function known_positional_typed_external_function

    subroutine validate_explicit_interface_for_subroutine_call(arena, scopes, &
            cache, errors, &
            expr, expr_index)
        type(ast_arena_t), intent(in) :: arena
        type(scope_stack_t), intent(inout) :: scopes
        type(identifier_table_t), intent(in) :: cache
        type(error_collection_t), intent(inout) :: errors
        type(subroutine_call_node), intent(in) :: expr
        integer, intent(in) :: expr_index

        character(len=:), allocatable :: proc_name, binding_error
        type(declaration_binding_t) :: binding

        if (.not. allocated(expr%name)) return
        if (len_trim(expr%name) == 0) return

        proc_name = to_lower(trim(expr%name))
        ! A type-bound designator has its interface in the derived type,
        ! not in the lexical cache of ordinary procedure names.
        if (is_part_reference(proc_name)) return
        if (is_intrinsic_subroutine(proc_name)) return
        call resolve_name_at_node(arena, expr_index, proc_name, binding, binding_error)
        if (binding%found .and. binding%binding_kind == BINDING_GENERIC_INTERFACE) return
        if (has_explicit_interface_in_cache(cache, proc_name)) return

        ! Preserve the unresolved AST for the interpreter's disabled legacy
        ! CALL SYSTEM trap. The consumer independently verifies CHARACTER
        ! type/kind and never evaluates this argument or dispatches a command.
        ! The separate IMPLICIT NONE (EXTERNAL) check is not exempted.
        if (proc_name == "system" .and. .not. binding%found) then
            if (len_trim(binding_error) == 0 .and. allocated(expr%arg_indices)) then
                if (size(expr%arg_indices) == 1) then
                    if (arena%has_node_at(expr%arg_indices(1))) then
                        select type (actual => arena%entries(expr%arg_indices(1))%node)
                        type is (assignment_node)
                            ! A keyword argument is not the legacy positional form.
                        class default
                            return
                        end select
                    end if
                end if
            end if
        end if

        ! A bundled external with this bounded scalar profile does not need
        ! an explicit interface (F2018 15.4.2.2). This is neither a spelling
        ! whitelist nor a lexical import, and it cannot authorize a call to
        ! an unknown executable symbol. Retain the independent whole-file
        ! explicit-interface requirements and all other source diagnostics.
        if (.not. binding%found .and. len_trim(binding_error) == 0) then
            if (known_positional_standalone_subroutine(arena, expr_index, &
                                                       expr, proc_name)) return
        end if

        call emit_missing_explicit_interface(errors, expr%name, expr%line, &
            expr%column)
    end subroutine validate_explicit_interface_for_subroutine_call

    logical function known_positional_standalone_subroutine(arena, call_index, &
            call_node, name) result(known)
        type(ast_arena_t), intent(in) :: arena
        integer, intent(in) :: call_index
        type(subroutine_call_node), intent(in) :: call_node
        character(*), intent(in) :: name
        integer :: caller, root, i, child, candidate, caller_count, nargs

        known = .false.
        caller = enclosing_scope_index(arena, call_index)
        if (.not. arena%has_node_at(caller)) return
        select type (scope => arena%entries(caller)%node)
        type is (program_node)
        type is (subroutine_def_node)
        class default
            return
        end select
        root = arena%entries(caller)%parent_index
        if (.not. arena%has_node_at(root)) return
        if (arena%entries(root)%parent_index /= 0) return

        nargs = 0
        if (allocated(call_node%arg_indices)) then
            nargs = size(call_node%arg_indices)
            if (nargs > MAX_POSITIONAL_ACTUALS) return
            do i = 1, nargs
                child = call_node%arg_indices(i)
                if (.not. arena%has_node_at(child)) return
                select type (arg => arena%entries(child)%node)
                type is (assignment_node)
                    return ! Keyword association requires an explicit interface.
                end select
            end do
        end if

        candidate = 0
        caller_count = 0
        select type (container => arena%entries(root)%node)
        type is (multi_unit_container_node)
            if (.not. allocated(container%body_indices)) return
            if (size(container%body_indices) > 2073) return
            do i = 1, size(container%body_indices)
                child = container%body_indices(i)
                if (.not. arena%has_node_at(child)) cycle
                if (arena%entries(child)%parent_index /= root) cycle
                if (child == caller) caller_count = caller_count + 1
                select type (unit => arena%entries(child)%node)
                type is (subroutine_def_node)
                    if (.not. names_match(unit%name, name)) cycle
                    if (candidate /= 0) return
                    candidate = child
                type is (function_def_node)
                    if (names_match(unit%name, name)) return
                type is (module_node)
                    if (names_match(unit%name, name)) return
                type is (program_node)
                    if (names_match(unit%name, name)) return
                end select
            end do
        class default
            return
        end select
        if (candidate == 0 .or. caller_count /= 1) return
        select type (unit => arena%entries(candidate)%node)
        type is (subroutine_def_node)
            known = simple_standalone_subroutine_formals(arena, unit, nargs)
        end select
    end function known_positional_standalone_subroutine

    logical function simple_standalone_subroutine_formals(arena, unit, nargs) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(subroutine_def_node), intent(in) :: unit
        integer, intent(in) :: nargs
        ok = .false.
        if (unit%is_recursive) return
        if (allocated(unit%bind_c_clause)) then
            if (len_trim(unit%bind_c_clause)/=0) return
        end if
        if (allocated(unit%prefix_keywords)) then
            if (size(unit%prefix_keywords)>1) return
            if (size(unit%prefix_keywords)==1) then
                if (to_lower(trim(unit%prefix_keywords(1)))/='pure') return
            end if
        end if
        ok = simple_external_formals(arena,unit%param_indices,unit%body_indices,nargs,.false.)
    end function simple_standalone_subroutine_formals

    logical function has_prefix_or_binding(prefix,binding) result(found)
        character(16), allocatable, intent(in) :: prefix(:)
        character(:), allocatable, intent(in) :: binding
        found = .false.
        if (allocated(prefix)) found = size(prefix) /= 0
        if (allocated(binding)) found = found .or. len_trim(binding) /= 0
    end function has_prefix_or_binding

    logical function simple_external_primitive_type(decl,numeric_only) result(ok)
        type(declaration_node), intent(in) :: decl
        logical, intent(in), optional :: numeric_only
        character(:), allocatable :: ty
        integer :: i
        ok = .false.
        if (.not. allocated(decl%type_name)) return
        ty = to_lower(trim(decl%type_name)); i = index(ty, '(')
        if (i>0) ty = trim(ty(:i-1))
        ok = ty=='integer'.or.ty=='real'.or.ty=='logical'
        if (present(numeric_only)) then
            if (numeric_only.and.ty=='logical') ok=.false.
        end if
    end function simple_external_primitive_type

    ! Only the caller's result declaration can use this exception: the
    ! original scalar-dummy and positional-argument checks are unchanged.
    logical function simple_external_complex8_result(arena,decl) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer :: child, i
        character(:), allocatable :: ty
        ok = .false.
        if (.not. allocated(decl%type_name)) return
        ty = to_lower(trim(decl%type_name)); i = index(ty, '(')
        if (i>0) ty = trim(ty(:i-1))
        if (ty/='complex') return
        child=decl%kind_selector_index
        if (.not. arena%has_node_at(child)) return
        select type (selector => arena%entries(child)%node)
        type is (literal_node)
            if (selector%literal_kind/=LITERAL_INTEGER.or..not.allocated(selector%value)) return
            ok = trim(adjustl(selector%value))=='8'
        end select
    end function simple_external_complex8_result

    logical function simple_external_character_one_result(decl) result(ok)
        type(declaration_node), intent(in) :: decl
        character(:), allocatable :: ty
        integer :: i
        ok = .false.
        if (.not. allocated(decl%type_name).or.decl%kind_selector_index/=0) return
        ty = to_lower(trim(decl%type_name)); i = index(ty,'(')
        if (i>0) ty = trim(ty(:i-1))
        if (ty/='character') return
        if (decl%has_character_length) then
            if (.not. allocated(decl%character_length_expr)) return
            if (trim(adjustl(decl%character_length_expr))/='1') return
        end if
        ok = .true.
    end function simple_external_character_one_result

    logical function simple_external_assumed_character(decl) result(ok)
        type(declaration_node), intent(in) :: decl
        character(:), allocatable :: ty
        integer :: i
        ok = .false.
        if (.not. allocated(decl%type_name) .or. .not. decl%has_character_length .or. &
            .not. allocated(decl%character_length_expr)) return
        if (decl%kind_selector_index /= 0) return
        ty = to_lower(trim(decl%type_name)); i = index(ty, '(')
        if (i>0) ty = trim(ty(:i-1))
        ok = ty == 'character' .and. trim(adjustl(decl%character_length_expr)) == '*'
    end function simple_external_assumed_character

    ! An explicitly typed numeric assumed-size vector uses sequence
    ! association, not an assumed-shape descriptor. The interpreter validates
    ! the private actual storage and its omitted-INTENT read-only proof.
    logical function simple_external_declared_star(arena,decl) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer :: child
        ok=.false.
        if (.not.simple_external_primitive_type(decl,numeric_only=.true.)) return
        if (.not.decl%is_array.or..not.allocated(decl%dimension_indices)) return
        if (size(decl%dimension_indices)/=1) return
        child=decl%dimension_indices(1)
        if (.not.arena%has_node_at(child)) return
        select type (bound=>arena%entries(child)%node)
        type is (array_bounds_node)
            ok=bound%is_assumed_size.and..not.bound%is_assumed_shape.and..not.bound%is_deferred_shape.and. &
               .not.bound%is_assumed_rank.and.all([bound%lower_bound_index,bound%upper_bound_index,bound%stride_index]==0)
        end select
    end function simple_external_declared_star

    logical function simple_external_formals(arena,params,body,nargs,read_only) result(ok)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: params(:),body(:)
        integer, intent(in) :: nargs
        logical, intent(in) :: read_only
        character(:), allocatable :: name
        integer :: i, j, k, child, nformals, found
        logical :: matches

        ok = .false.
        nformals = 0
        if (allocated(params)) nformals = size(params)
        if (nargs /= nformals) return
        if (nformals > 0 .and. .not. allocated(body)) return

        do i = 1, nformals
            child = params(i)
            if (.not. arena%has_node_at(child)) return
            select type (formal => arena%entries(child)%node)
            type is (parameter_declaration_node)
                if (.not. allocated(formal%name)) return
                name = to_lower(trim(formal%name))
                if (len(name) == 0) return
            class default
                return
            end select

            found = 0
            do j = 1, size(body)
                child = body(j)
                if (.not. arena%has_node_at(child)) cycle
                select type (decl => arena%entries(child)%node)
                type is (declaration_node)
                    matches = names_match(decl%var_name, name)
                    if (.not. matches .and. allocated(decl%var_names)) then
                        do k = 1, size(decl%var_names)
                            if (to_lower(trim(decl%var_names(k))) == name) matches = .true.
                        end do
                    end if
                    if (.not. matches) cycle
                    if (found /= 0) return
                    if (decl%is_array .or. allocated(decl%dimension_indices)) then
                        if (read_only) then
                            if (.not. simple_external_function_array(arena,decl)) return
                        else if (decl%has_intent) then
                            if (nformals/=4.or.i<2.or.i>4) return
                            select case(i)
                            case(2)
                                if (.not.simple_external_explicit_square(arena,decl,params,2,'in')) return
                            case(3)
                                if (.not.simple_external_explicit_square(arena,decl,params,2,'out').and. &
                                    .not.simple_external_explicit_square(arena,decl,params,1,'in')) return
                            case(4)
                                if (.not.simple_external_explicit_square(arena,decl,params,1,'out')) return
                            end select
                        else if (.not.simple_external_declared_star(arena,decl)) then
                            if (.not. simple_external_explicit_array(arena,decl,params,body)) then
                                if (nformals==4.and.i==3.and.simple_external_augmented_matrix(arena,decl,params,body)) then
                                    ! Independent attestation of A(N,N+NRHS).
                                else if (nformals==4.and.i==4.and.simple_external_border_bounds(arena,decl,params,body)) then
                                    ! Independent rank-two shift attestation.
                                else if (nformals==4.and.i==4.and.simple_external_expand_shape(arena,decl,params,body)) then
                                    ! Checked one-axis expansion.
                                else if ((nformals==8.and.i==8).or.(nformals==6.and.i==6).or.(nformals==7.and.i==7)) then
                                    if (.not.simple_external_expand_shape(arena,decl,params,body)) return
                                else if ((nformals>=2.and.nformals<=4).and.i==2) then
                                    if (.not.simple_external_named_real8_matrix(arena,decl,params,body)) return
                                else if ((nformals>2.and.(nformals/=4.or.i/=4)).or. &
                                    .not.simple_external_fixed_real8_array(arena,decl,body)) then
                                    return
                                end if
                            end if
                        end if
                    else if (.not. simple_external_primitive_type(decl)) then
                        if (decl%has_intent .or. .not. simple_external_assumed_character(decl)) return
                    end if
                    if (decl%is_optional .or. decl%is_allocatable .or. decl%is_pointer .or. &
                        decl%is_target .or. decl%is_value .or. decl%is_volatile .or. &
                        decl%is_asynchronous .or. decl%is_contiguous .or. &
                        decl%is_external .or. decl%is_bind_c .or. decl%is_parameter .or. &
                        decl%is_save .or. decl%is_inferred .or. decl%has_initializer .or. &
                        decl%is_unsigned .or. decl%is_protected) return
                    if (decl%has_intent) then
                        if (.not. allocated(decl%intent)) return
                        select case (to_lower(trim(decl%intent)))
                        case ('in')
                        case ('out', 'inout')
                            if (read_only) return
                        case default
                            return
                        end select
                    else
                        ! INTENT itself is not a mandatory explicit-interface
                        ! condition for this plain scalar. Preserve its source
                        ! absence; the interpreter independently proves and
                        ! checks any supported effects before running it.
                        if (allocated(decl%intent)) then
                            if (len_trim(decl%intent)/=0) return
                        end if
                        ! An array reached this point only after the independent
                        ! explicit-shape and payload gate above.
                        if (.not.(decl%is_array.or.allocated(decl%dimension_indices))) then
                            if (.not. simple_external_primitive_type(decl,numeric_only=read_only) .and. &
                                .not. simple_external_assumed_character(decl)) return
                        end if
                    end if
                    found = child
                end select
            end do
            if (found == 0) return
        end do
        ok = .true.
    end function simple_external_formals

    ! Plain intrinsic explicit-shape dummies do not require an explicit
    ! interface. Check source shape and attributes here; bound expressions
    ! and omitted-INTENT effects are independently checked by the consumer.
    logical function simple_external_function_array(arena,decl) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer :: i, axis, child
        character(:), allocatable :: ty
        ok=.false.
        if (.not. decl%is_array.or..not.allocated(decl%dimension_indices)) return
        if (.not.allocated(decl%type_name)) return
        ty=to_lower(trim(decl%type_name)); i=index(ty,'(')
        if (i>0) ty=trim(ty(:i-1))
        if (.not.simple_external_primitive_type(decl).and.ty/='character'.and.ty/='complex') return
        if (size(decl%dimension_indices)<1.or.size(decl%dimension_indices)>3) return
        do axis=1,size(decl%dimension_indices)
            child=decl%dimension_indices(axis)
            if (.not.arena%has_node_at(child)) return
            select type (bound=>arena%entries(child)%node)
            type is (range_expression_node)
                if (bound%start_index<=0.or.bound%end_index<=0.or.bound%stride_index>0) return
                if (.not.scalar_bound(bound%start_index).or..not.scalar_bound(bound%end_index)) return
            class default
                if (.not.scalar_bound(child)) return
            end select
        end do
        ok=.true.
    contains
        logical function scalar_bound(child) result(valid)
            integer, intent(in) :: child
            valid=.false.
            if (.not.arena%has_node_at(child)) return
            select type(bound=>arena%entries(child)%node)
            type is (literal_node)
                valid=bound%literal_kind==LITERAL_INTEGER
            type is (identifier_node)
                if (allocated(bound%name)) valid=bound%name/='*'.and.bound%name/=':'
            type is (binary_op_node)
                valid=.true.
            type is (call_or_subscript_node)
                valid=.true.
            end select
        end function
    end function simple_external_function_array

    ! A plain explicit-shape dummy of rank one to three does not itself
    ! require an explicit interface. The consumer separately attests each
    ! declarator bound and derives effects; keep omitted INTENT in the AST.
    ! The consumer independently validates every effect and sequence actual.
    ! Here attest a plain rank-one explicit shape, not an assumed shape and
    ! not a profile requiring a descriptor-bearing explicit interface.
    ! The consumer independently attests storage, effects and actuals.
    logical function simple_external_named_real8_matrix(arena,decl,params,body) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer, allocatable, intent(in) :: params(:),body(:)
        integer :: x,y
        ok=.false.
        if (.not.allocated(decl%dimension_indices).or..not.allocated(params)) return
        if (size(decl%dimension_indices)/=2.or.(size(params)<2.or.size(params)>4)) return
        x=decl%dimension_indices(1); y=decl%dimension_indices(2)
        if (.not.arena%has_node_at(x).or..not.arena%has_node_at(y).or..not.arena%has_node_at(params(1))) return
        select type (named=>arena%entries(x)%node)
        type is (identifier_node)
            if (.not.allocated(named%name)) return
        class default
            return
        end select
        select type (bound=>arena%entries(y)%node)
        type is (identifier_node)
            if (.not.allocated(bound%name)) return
            select type (lead=>arena%entries(params(1))%node)
            type is (parameter_declaration_node)
                if (.not.names_match(lead%name,to_lower(trim(bound%name)))) return
            class default
                return
            end select
        class default
            return
        end select
        if (.not.simple_external_explicit_bound(arena,decl,params,body,y)) return
        ok=simple_external_fixed_real8_array(arena,decl,body,leading_only=.true.)
    end function simple_external_named_real8_matrix

    logical function simple_external_fixed_real8_array(arena,decl,body,leading_only) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer, allocatable, intent(in) :: body(:)
        character(:), allocatable :: ty,name
        integer :: i,k,found,rank
        logical,optional,intent(in) :: leading_only
        ok=.false.; rank=1
        if (present(leading_only)) then
            if (leading_only) rank=2
        end if
        if (.not.allocated(decl%type_name).or..not.decl%is_array.or..not.allocated(decl%dimension_indices)) return
        if (size(decl%dimension_indices)/=rank) return
        ty=to_lower(trim(decl%type_name)); i=index(ty,'(')
        if (i>0) ty=trim(ty(:i-1))
        if (ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index)) return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if (kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value)) return
            if (trim(adjustl(kind%value))/='8') return
        class default
            return
        end select
        i=decl%dimension_indices(1)
        if (.not.arena%has_node_at(i)) return
        select type(bound=>arena%entries(i)%node)
        type is(literal_node)
            ok=bound%literal_kind==LITERAL_INTEGER
            return
        type is(identifier_node)
            if (.not.allocated(bound%name)) return
            name=to_lower(trim(bound%name))
        class default
            return
        end select
        if (.not.allocated(body)) return
        found=0
        do k=1,size(body)
            if (.not.arena%has_node_at(body(k))) cycle
            select type(constant=>arena%entries(body(k))%node)
            type is(declaration_node)
                if (.not.names_match(constant%var_name,name)) cycle
                if (found/=0.or..not.constant%is_parameter.or.constant%is_array.or. &
                    .not.allocated(constant%type_name).or..not.constant%has_initializer.or. &
                    constant%line>=decl%line) return
                ty=to_lower(trim(constant%type_name)); i=index(ty,'(')
                if (i>0) ty=trim(ty(:i-1))
                if (ty/='integer'.or..not.arena%has_node_at(constant%initializer_index)) return
                select type(init=>arena%entries(constant%initializer_index)%node)
                type is(literal_node)
                    if (init%literal_kind/=LITERAL_INTEGER) return
                class default
                    return
                end select
                found=body(k)
            end select
        end do
        ok=found/=0
    end function simple_external_fixed_real8_array

    logical function simple_external_fixed_small_square(arena,decl) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer::i,j
        character(1)::extent
        character(:),allocatable::ty
        ok=.false.;extent='?'
        if(.not.decl%is_array.or..not.allocated(decl%dimension_indices).or..not.allocated(decl%type_name))return
        if(size(decl%dimension_indices)/=2)return
        ty=to_lower(trim(decl%type_name));i=index(ty,'(')
        if(i>0)ty=trim(ty(:i-1))
        if(ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index))return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if(kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value))return
            if(trim(adjustl(kind%value))/='8')return
        class default
            return
        end select
        do j=1,2
            i=decl%dimension_indices(j)
            if(.not.arena%has_node_at(i))return
            select type(bound=>arena%entries(i)%node)
            type is(literal_node)
                if(bound%literal_kind/=LITERAL_INTEGER.or..not.allocated(bound%value))return
                select case(trim(adjustl(bound%value)))
                case('2','3','4','5')
                case default
                    return
                end select
                if(j==1)extent=trim(adjustl(bound%value))
                if(trim(adjustl(bound%value))/=extent)return
            class default
                return
            end select
        end do
        ok=.true.
    end function

    logical function simple_external_matrix_two_extents(arena,decl,params,body) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer::axis,j,idx
        character(:),allocatable::ty
        ok=.false.
        if(.not.allocated(decl%dimension_indices).or..not.allocated(decl%type_name).or..not.allocated(params))return
        if(size(decl%dimension_indices)/=2.or.(size(params)/=3.and.size(params)/=4))return
        ty=to_lower(trim(decl%type_name));j=index(ty,'(')
        if(j>0)ty=trim(ty(:j-1))
        if(ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index))return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if(kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value))return
            if(trim(adjustl(kind%value))/='8')return
        class default
            return
        end select
        do axis=1,2
            idx=decl%dimension_indices(axis)
            if(.not.arena%has_node_at(idx).or..not.arena%has_node_at(params(axis)))return
            select type(bound=>arena%entries(idx)%node)
            type is(identifier_node)
                if(.not.allocated(bound%name))return
                select type(param=>arena%entries(params(axis))%node)
                type is(parameter_declaration_node)
                    if(.not.names_match(param%name,to_lower(trim(bound%name))))return
                class default
                    return
                end select
            class default
                return
            end select
            if(.not.simple_external_explicit_bound(arena,decl,params,body,idx))return
        end do
        ok=.true.
    end function

    logical function simple_external_explicit_square(arena,decl,params,rank,direction) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:)
        integer,intent(in)::rank
        character(*),intent(in)::direction
        integer::i,j
        character(:),allocatable::ty,label
        ok=.false.
        if(.not.decl%is_array.or..not.allocated(decl%dimension_indices).or..not.allocated(decl%type_name).or. &
           .not.allocated(decl%intent).or..not.allocated(params))return
        if(size(decl%dimension_indices)/=rank.or.size(params)/=4)return
        label=to_lower(trim(decl%intent))
        if(label/=direction)return
        ty=to_lower(trim(decl%type_name));i=index(ty,'(')
        if(i>0)ty=trim(ty(:i-1))
        if(ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index))return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if(kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value))return
            if(trim(adjustl(kind%value))/='8')return
        class default
            return
        end select
        if(.not.arena%has_node_at(params(1)))return
        do j=1,rank
            i=decl%dimension_indices(j)
            if(.not.arena%has_node_at(i))return
            select type(bound=>arena%entries(i)%node)
            type is(identifier_node)
                if(.not.allocated(bound%name))return
                select type(formal=>arena%entries(params(1))%node)
                type is(parameter_declaration_node)
                    if(.not.names_match(formal%name,to_lower(trim(bound%name))))return
                class default
                    return
                end select
            class default
                return
            end select
        end do
        ok=.true.
    end function

    logical function simple_external_augmented_matrix(arena,decl,params,body) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer::root,slots(3),j,k
        character(:),allocatable::ty
        ok=.false.
        if(.not.decl%is_array.or..not.allocated(decl%dimension_indices).or..not.allocated(decl%type_name))return
        if(size(decl%dimension_indices)/=2.or.size(params)/=4)return
        ty=to_lower(trim(decl%type_name));j=index(ty,'(')
        if(j>0)ty=trim(ty(:j-1))
        if(ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index))return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if(kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value))return
            if(trim(adjustl(kind%value))/='8')return
        class default
            return
        end select
        root=decl%dimension_indices(2)
        if(.not.arena%has_node_at(root))return
        select type(node=>arena%entries(root)%node)
        type is(binary_op_node)
            if(.not.allocated(node%operator))return
            if(node%operator/='+')return
            slots=[decl%dimension_indices(1),node%left_index,node%right_index]
        class default
            return
        end select
        do j=1,3
            k=merge(1,2,j<3)
            if(.not.arena%has_node_at(slots(j)).or..not.arena%has_node_at(params(k)))return
            select type(bound=>arena%entries(slots(j))%node)
            type is(identifier_node)
                if(.not.allocated(bound%name))return
                select type(formal=>arena%entries(params(k))%node)
                type is(parameter_declaration_node)
                    if(.not.names_match(formal%name,to_lower(trim(bound%name))))return
                class default
                    return
                end select
            class default
                return
            end select
            if(.not.simple_external_explicit_bound(arena,decl,params,body,slots(j)))return
        end do
        ok=.true.
    end function

    logical function simple_external_border_bounds(arena,decl,params,body) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer::j,r,i,k
        character(1)::op
        ok=.false.;op="?"
        if(.not.decl%is_array.or..not.allocated(decl%dimension_indices))return
        if(size(decl%dimension_indices)/=2)return
        if(.not.simple_external_primitive_type(decl,numeric_only=.true.))return
        do j=1,2
            r=decl%dimension_indices(j)
            if(.not.arena%has_node_at(r).or..not.arena%has_node_at(params(j)))return
            select type(node=>arena%entries(r)%node)
            type is(binary_op_node)
                if(.not.allocated(node%operator))return
                if(node%operator/='+'.and.node%operator/='-')return
                if(j==1)op=node%operator
                if(node%operator/=op)return
                i=node%left_index;k=node%right_index
            class default
                return
            end select
            if(.not.arena%has_node_at(i).or..not.arena%has_node_at(k))return
            select type(bound=>arena%entries(i)%node)
            type is(identifier_node)
                if(.not.allocated(bound%name))return
                select type(param=>arena%entries(params(j))%node)
                type is(parameter_declaration_node)
                    if(.not.names_match(param%name,to_lower(trim(bound%name))))return
                class default
                    return
                end select
            class default
                return
            end select
            select type(lit=>arena%entries(k)%node)
            type is(literal_node)
                if(lit%literal_kind/=LITERAL_INTEGER.or..not.allocated(lit%value))return
                if(trim(adjustl(lit%value))/='2')return
            class default
                return
            end select
            if(.not.simple_external_explicit_bound(arena,decl,params,body,i))return
        end do
        ok=.true.
    end function

    logical function simple_external_expand_shape(arena,decl,params,body) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer::axis,root,left,right,first,fat,literal,i,r,head,tail,before,after,product,operands(4),slots(4)
        character(:),allocatable::ty
        ok=.false.
        if(.not.decl%is_array.or..not.allocated(decl%dimension_indices).or..not.allocated(decl%type_name))return
        r=size(decl%dimension_indices)
        if(r<1.or.r>3)return
        if(size(params)/=2*r+2.and.(size(params)/=7.or.r/=2).and.(size(params)/=6.or.r/=1))return
        ty=to_lower(trim(decl%type_name));i=index(ty,'(')
        if(i>0)ty=trim(ty(:i-1))
        if(ty/='real'.or..not.arena%has_node_at(decl%kind_selector_index))return
        select type(kind=>arena%entries(decl%kind_selector_index)%node)
        type is(literal_node)
            if(kind%literal_kind/=LITERAL_INTEGER.or..not.allocated(kind%value))return
            if(trim(adjustl(kind%value))/='8')return
        class default
            return
        end select
        do axis=1,r
            root=decl%dimension_indices(axis)
            if(r==1.and.size(params)==6)then
                if(.not.expand_binary(root,'+',head,after))return
                if(.not.expand_binary(head,'+',tail,literal))return
                if(.not.expand_one(literal))return
                if(.not.expand_binary(tail,'+',before,product))return
                if(.not.expand_binary(product,'*',left,right))return
                if(.not.expand_binary(left,'-',first,literal))return
                if(.not.expand_one(literal))return
                if(.not.expand_binary(right,'+',fat,literal))return
                if(.not.expand_one(literal))return
                operands=[first,before,fat,after];slots=[1,3,4,5]
                do i=1,4
                    if(.not.expand_formal(operands(i),slots(i)))return
                    if(.not.simple_external_explicit_bound(arena,decl,params,body,operands(i)))return
                end do
                cycle
            end if
            if(size(params)==7)then
                if(.not.expand_binary(root,'*',first,fat))return
                if(.not.expand_formal(first,axis).or..not.expand_formal(fat,axis+3))return
                if(.not.simple_external_explicit_bound(arena,decl,params,body,first).or. &
                   .not.simple_external_explicit_bound(arena,decl,params,body,fat))return
                cycle
            end if
            if(.not.expand_binary(root,'+',left,literal))return
            if(.not.expand_one(literal))return
            if(.not.expand_binary(left,'*',root,right))return
            if(.not.expand_binary(root,'-',first,literal))return
            if(.not.expand_one(literal))return
            if(.not.expand_binary(right,'+',fat,literal))return
            if(.not.expand_one(literal))return
            if(.not.expand_formal(first,axis).or..not.expand_formal(fat,axis+r+1))return
            if(.not.simple_external_explicit_bound(arena,decl,params,body,first).or. &
               .not.simple_external_explicit_bound(arena,decl,params,body,fat))return
        end do
        ok=.true.
    contains
        logical function expand_binary(idx,op,a,b)
            integer,intent(in)::idx
            character(*),intent(in)::op
            integer,intent(out)::a,b
            a=0;b=0;expand_binary=.false.
            if(.not.arena%has_node_at(idx))return
            select type(node=>arena%entries(idx)%node)
            type is(binary_op_node)
                if(.not.allocated(node%operator))return
                if(node%operator/=op)return
                a=node%left_index;b=node%right_index
                expand_binary=.true.
            end select
        end function
        logical function expand_one(idx)
            integer,intent(in)::idx
            expand_one=.false.
            if(.not.arena%has_node_at(idx))return
            select type(node=>arena%entries(idx)%node)
            type is(literal_node)
                if(.not.allocated(node%value))return
                expand_one=node%literal_kind==LITERAL_INTEGER.and.trim(node%value)=='1'
            end select
        end function
        logical function expand_formal(idx,slot)
            integer,intent(in)::idx,slot
            expand_formal=.false.
            if(.not.arena%has_node_at(idx).or..not.arena%has_node_at(params(slot)))return
            select type(node=>arena%entries(idx)%node)
            type is(identifier_node)
                if(.not.allocated(node%name))return
                select type(param=>arena%entries(params(slot))%node)
                type is(parameter_declaration_node)
                    expand_formal=names_match(param%name,to_lower(trim(node%name)))
                end select
            end select
        end function
    end function

    logical function simple_external_explicit_array(arena,decl,params,body) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer, allocatable, intent(in) :: params(:),body(:)
        integer :: axis,child,rank,i,roots(2),k,slots(2),slot
        character(:), allocatable :: ty

        ok=.false.
        if (.not. decl%is_array.or..not.allocated(decl%dimension_indices)) return
        rank=size(decl%dimension_indices)
        if (rank<1.or.rank>3) return
        if (.not. simple_external_primitive_type(decl,numeric_only=.true.)) then
            if (rank<2.or..not.allocated(decl%type_name)) return
            ty=to_lower(trim(decl%type_name)); i=index(ty,'(')
            if (i>0) ty=trim(ty(:i-1))
            if (ty/='logical'.and.ty/='complex'.and..not.simple_external_assumed_character(decl)) return
        end if
        do axis=1,rank
            child=decl%dimension_indices(axis)
            if (.not. arena%has_node_at(child)) return
            select type (bound=>arena%entries(child)%node)
            type is (binary_op_node)
                if(simple_external_explicit_bound(arena,decl,params,body,child))cycle
                if(rank==1)then
                    if(simple_external_shifted_vector_bound(arena,decl,params,body,child))cycle
                end if
                if(rank==1.and.size(params)==6)then
                    if(simple_external_spacing_bound(arena,decl,params,body,child))cycle
                end if
                if(rank==1.and.(size(params)==5.or.size(params)==6))then
                    if(simple_external_sum_vector_bound(arena,decl,params,body,child))cycle
                end if
                if(rank/=1.or.size(params)<3.or.size(params)>4.or..not.allocated(bound%operator))return
                if(bound%operator/='*')return
                roots=[bound%left_index,bound%right_index]
                slots=[1,2]
                if(size(params)==4.and.allocated(decl%var_name))then
                    if(arena%has_node_at(params(4)).and.arena%has_node_at(roots(1)))then
                        select type(out=>arena%entries(params(4))%node)
                        type is(parameter_declaration_node)
                            if(names_match(out%name,to_lower(trim(decl%var_name))))then
                                slots=[1,3]
                                select type(lhs=>arena%entries(roots(1))%node)
                                type is(identifier_node)
                                    if(allocated(lhs%name).and.arena%has_node_at(params(3)))then
                                        select type(other=>arena%entries(params(3))%node)
                                        type is(parameter_declaration_node)
                                            if(names_match(other%name,to_lower(trim(lhs%name))))slots=[3,1]
                                        end select
                                    end if
                                end select
                            end if
                        end select
                    end if
                end if
                do k=1,2
                    slot=slots(k)
                    if(.not.arena%has_node_at(roots(k)).or..not.arena%has_node_at(params(slot)))return
                    select type (leaf=>arena%entries(roots(k))%node)
                    type is(identifier_node)
                        if(.not.allocated(leaf%name))return
                        select type (formal=>arena%entries(params(slot))%node)
                        type is(parameter_declaration_node)
                            if(.not.names_match(formal%name,to_lower(trim(leaf%name))))return
                        class default
                            return
                        end select
                    class default
                        return
                    end select
                    if(.not.simple_external_explicit_bound(arena,decl,params,body,roots(k)))return
                end do
            type is (range_expression_node)
                if(bound%start_index<=0.or.bound%end_index<=0.or.bound%stride_index>0) return
                if(.not.simple_external_explicit_bound(arena,decl,params,body,bound%start_index)) return
                if(.not.simple_external_explicit_bound(arena,decl,params,body,bound%end_index)) then
                    if(rank/=1.or..not.simple_external_histogram_bound(arena,decl,params,body, &
                        bound%start_index,bound%end_index))return
                end if
            class default
                if(.not.simple_external_explicit_bound(arena,decl,params,body,child)) return
            end select
        end do
        ok=.true.
    end function simple_external_explicit_array

    logical function simple_external_shifted_vector_bound(arena,decl,params,body,root) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer,intent(in)::root
        integer::l,r,axis
        character(:),allocatable::ty
        ok=.false.
        if(size(params)/=4.and.size(params)/=3)return
        if(.not.allocated(decl%type_name).or..not.allocated(decl%var_name))return
        axis=merge(2,3,size(params)==4)
        ty=to_lower(trim(decl%type_name))
        if(ty/='real'.and.index(ty,'real(')/=1)return
        if(.not.arena%has_node_at(root).or..not.arena%has_node_at(params(axis)).or. &
           .not.arena%has_node_at(params(1)))return
        select type(formal=>arena%entries(params(axis))%node)
        type is(parameter_declaration_node)
            if(.not.names_match(formal%name,to_lower(trim(decl%var_name))))return
        class default
            return
        end select
        select type(bound=>arena%entries(root)%node)
        type is(binary_op_node)
            if(.not.allocated(bound%operator))return
            if(bound%operator/='+')return
            l=bound%left_index;r=bound%right_index
        class default
            return
        end select
        if(.not.arena%has_node_at(l).or..not.arena%has_node_at(r))return
        select type(left=>arena%entries(l)%node)
        type is(identifier_node)
            if(.not.allocated(left%name))return
            select type(formal=>arena%entries(params(1))%node)
            type is(parameter_declaration_node)
                if(.not.names_match(formal%name,to_lower(trim(left%name))))return
            class default
                return
            end select
        class default
            return
        end select
        select type(right=>arena%entries(r)%node)
        type is(literal_node)
            if(right%literal_kind/=LITERAL_INTEGER.or..not.allocated(right%value))return
            if(trim(right%value)/='1')return
        class default
            return
        end select
        ok=simple_external_explicit_bound(arena,decl,params,body,l)
    end function

    logical function simple_external_sum_vector_bound(arena,decl,params,body,root) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer,intent(in)::root
        integer::r,t,j,k,operands(2)
        ok=.false.;r=root
        if((size(params)/=5.and.size(params)/=6).or..not.arena%has_node_at(root))return
        select type(node=>arena%entries(root)%node)
        type is(binary_op_node)
            if(.not.allocated(node%operator))return
            if(node%operator=='-')then
                if(size(params)==6)return
                r=node%left_index;t=node%right_index
                if(.not.arena%has_node_at(t))return
                select type(unit=>arena%entries(t)%node)
                type is(literal_node)
                    if(unit%literal_kind/=LITERAL_INTEGER.or..not.allocated(unit%value))return
                    if(trim(unit%value)/='1')return
                class default
                    return
                end select
            end if
        class default
            return
        end select
        if(.not.arena%has_node_at(r))return
        select type(sum_node=>arena%entries(r)%node)
        type is(binary_op_node)
            if(.not.allocated(sum_node%operator))return
            if(sum_node%operator/='+')return
            operands=[sum_node%left_index,sum_node%right_index]
        class default
            return
        end select
        do j=1,2
            k=2*j-1;t=operands(j)
            if(.not.arena%has_node_at(t).or..not.arena%has_node_at(params(k)))return
            select type(leaf=>arena%entries(t)%node)
            type is(identifier_node)
                if(.not.allocated(leaf%name))return
                select type(formal=>arena%entries(params(k))%node)
                type is(parameter_declaration_node)
                    if(.not.names_match(formal%name,to_lower(trim(leaf%name))))return
                class default
                    return
                end select
            class default
                return
            end select
            if(.not.simple_external_explicit_bound(arena,decl,params,body,t))return
        end do
        ok=.true.
    end function

    logical function simple_external_spacing_bound(arena,decl,params,body,root) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer,intent(in)::root
        integer::l,r
        ok=.false.
        if(size(params)/=6.or..not.allocated(decl%type_name))return
        if(to_lower(trim(decl%type_name))/='integer')return
        if(.not.arena%has_node_at(root))return
        select type(node=>arena%entries(root)%node)
        type is(binary_op_node)
            if(.not.allocated(node%operator))return
            if(node%operator/='-')return
            l=node%left_index;r=node%right_index
        class default
            return
        end select
        if(.not.arena%has_node_at(l).or..not.arena%has_node_at(r).or..not.arena%has_node_at(params(3)))return
        select type(rhs=>arena%entries(r)%node)
        type is(literal_node)
            if(rhs%literal_kind/=LITERAL_INTEGER.or..not.allocated(rhs%value))return
            if(trim(rhs%value)/='1')return
        class default
            return
        end select
        select type(lhs=>arena%entries(l)%node)
        type is(identifier_node)
            if(.not.allocated(lhs%name))return
            select type(param=>arena%entries(params(3))%node)
            type is(parameter_declaration_node)
                if(.not.names_match(param%name,to_lower(trim(lhs%name))))return
            class default
                return
            end select
        class default
            return
        end select
        ok=simple_external_explicit_bound(arena,decl,params,body,l)
    end function

    logical function simple_external_histogram_bound(arena,decl,params,body,low,high) result(ok)
        type(ast_arena_t),intent(in)::arena
        type(declaration_node),intent(in)::decl
        integer,allocatable,intent(in)::params(:),body(:)
        integer,intent(in)::low,high
        integer::l,r,slot
        ok=.false.
        if((size(params)/=6.and.size(params)/=7).or..not.allocated(decl%type_name))return
        slot=merge(5,3,size(params)==6)
        if(to_lower(trim(decl%type_name))/='integer')return
        if(.not.arena%has_node_at(low).or..not.arena%has_node_at(high))return
        select type(lo=>arena%entries(low)%node)
        type is(literal_node)
            if(lo%literal_kind/=LITERAL_INTEGER.or..not.allocated(lo%value))return
            if(trim(lo%value)/='0')return
        class default
            return
        end select
        select type(hi=>arena%entries(high)%node)
        type is(binary_op_node)
            if(.not.allocated(hi%operator))return
            if(hi%operator/='+')return
            l=hi%left_index;r=hi%right_index
        class default
            return
        end select
        if(.not.arena%has_node_at(l).or..not.arena%has_node_at(r).or..not.arena%has_node_at(params(slot)))return
        select type(lhs=>arena%entries(l)%node)
        type is(identifier_node)
            if(.not.allocated(lhs%name))return
            select type(param=>arena%entries(params(slot))%node)
            type is(parameter_declaration_node)
                if(.not.names_match(param%name,to_lower(trim(lhs%name))))return
            class default
                return
            end select
        class default
            return
        end select
        select type(rhs=>arena%entries(r)%node)
        type is(literal_node)
            if(rhs%literal_kind/=LITERAL_INTEGER.or..not.allocated(rhs%value))return
            if(trim(rhs%value)/='1')return
        class default
            return
        end select
        ok=simple_external_explicit_bound(arena,decl,params,body,l)
    end function

    logical function simple_external_explicit_bound(arena,decl,params,body,index) result(ok)
        type(ast_arena_t), intent(in) :: arena
        type(declaration_node), intent(in) :: decl
        integer, allocatable, intent(in) :: params(:),body(:)
        integer, intent(in) :: index
        integer :: j,k,child,found,formal_matches
        logical :: matches
        character(:), allocatable :: name,ty

        ok=.false.
        if (.not. arena%has_node_at(index)) return
        select type (bound=>arena%entries(index)%node)
        type is (literal_node)
            ok=bound%literal_kind==LITERAL_INTEGER
            return
        type is (binary_op_node)
            ! Signed INTEGER literals have a synthetic zero left operand.
            if(.not.allocated(bound%operator))return
            if(bound%operator/='+'.and.bound%operator/='-')return
            if(.not.arena%has_node_at(bound%left_index).or..not.arena%has_node_at(bound%right_index))return
            select type(zero=>arena%entries(bound%left_index)%node)
            type is(literal_node)
                if(zero%literal_kind/=LITERAL_INTEGER.or..not.allocated(zero%value))return
                if(zero%value/='0')return
            class default
                return
            end select
            select type(lit=>arena%entries(bound%right_index)%node)
            type is(literal_node)
                ok=lit%literal_kind==LITERAL_INTEGER
            end select
            return
        type is (identifier_node)
            if (.not. allocated(bound%name)) return
            name=to_lower(trim(bound%name))
        class default
            return
        end select
        if (.not. allocated(body).or..not.allocated(params)) return
        formal_matches=0
        do j=1,size(params)
            if(.not.arena%has_node_at(params(j)))cycle
            select type(param=>arena%entries(params(j))%node)
            type is(parameter_declaration_node)
                if(names_match(param%name,name))formal_matches=formal_matches+1
            end select
        end do
        if(formal_matches/=1)return
        found=0
        do j=1,size(body)
            child=body(j)
            if (.not. arena%has_node_at(child)) cycle
            select type (scalar=>arena%entries(child)%node)
            type is (declaration_node)
                matches=names_match(scalar%var_name,name)
                if(.not.matches.and.allocated(scalar%var_names))then
                    do k=1,size(scalar%var_names)
                        if(to_lower(trim(scalar%var_names(k)))==name)matches=.true.
                    end do
                end if
                if(.not.matches)cycle
                if (found/=0.or.scalar%line>decl%line.or. &
                    (scalar%line==decl%line.and.scalar%column>=decl%column)) return
                if (.not. allocated(scalar%type_name)) return
                ty=to_lower(trim(scalar%type_name))
                if (ty/='integer'.or.scalar%is_inferred.or.scalar%has_kind.or.scalar%has_intent.or. &
                    scalar%is_array.or.allocated(scalar%dimension_indices).or. &
                    scalar%is_parameter.or.scalar%is_optional.or.scalar%is_allocatable.or. &
                    scalar%is_pointer.or.scalar%is_target.or.scalar%is_value.or.scalar%is_external.or. &
                    scalar%is_volatile.or.scalar%is_asynchronous.or.scalar%has_initializer) return
                found=child
            end select
        end do
        ok=found/=0
    end function simple_external_explicit_bound

    logical function is_known_array_reference(scopes, name) result(is_array)
        type(scope_stack_t), intent(inout) :: scopes
        character(len=*), intent(in) :: name

        type(poly_type_t), allocatable :: scheme
        type(mono_type_t) :: mono

        is_array = .false.
        if (len_trim(name) == 0) return

        call scopes%lookup(name, scheme)
        if (.not. allocated(scheme)) return

        mono = scheme%get_mono()
        call mono%sync_from_arena()
        is_array = mono%kind == TARRAY
    end function is_known_array_reference

    subroutine build_explicit_interface_name_cache(arena, cache)
        type(ast_arena_t), intent(in) :: arena
        type(identifier_table_t), intent(inout) :: cache

        integer :: i

        if (.not. allocated(cache%buckets)) then
            call identifier_table_init(cache)
        end if
        call identifier_table_reset(cache)

        do i = 1, arena%size
            if (.not. allocated(arena%entries(i)%node)) cycle

            select type (node => arena%entries(i)%node)
                type is (interface_block_node)
                call cache_procedure_names_from_indices(arena, &
                    node%procedure_indices, &
                    cache)
                type is (module_node)
                call cache_procedure_names_from_indices(arena, &
                    node%procedure_indices, &
                    cache)
                type is (program_node)
                call cache_internal_procedure_names(arena, node%body_indices, &
                    cache)
                type is (function_def_node)
                call cache_internal_procedure_names(arena, node%body_indices, &
                    cache)
                type is (subroutine_def_node)
                call cache_internal_procedure_names(arena, node%body_indices, &
                    cache)
            class default
                cycle
            end select
        end do
    end subroutine build_explicit_interface_name_cache

    logical function has_explicit_interface_in_cache(cache, name) result(found)
        type(identifier_table_t), intent(in) :: cache
        character(len=*), intent(in) :: name

        found = .false.
        if (len_trim(name) == 0) return

        found = identifier_table_find(cache, name) > 0
    end function has_explicit_interface_in_cache

    subroutine cache_internal_procedure_names(arena, body_indices, cache)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: body_indices(:)
        type(identifier_table_t), intent(inout) :: cache

        integer :: i
        logical :: in_contains

        if (.not. allocated(body_indices)) return
        if (size(body_indices) == 0) return

        in_contains = .false.
        do i = 1, size(body_indices)
            if (.not. arena%has_node_at(body_indices(i))) cycle

            select type (node => arena%entries(body_indices(i))%node)
                type is (contains_node)
                in_contains = .true.
                type is (function_def_node)
                if (in_contains) call cache_allocated_name(node%name, cache)
                type is (subroutine_def_node)
                if (in_contains) call cache_allocated_name(node%name, cache)
            class default
                cycle
            end select
        end do
    end subroutine cache_internal_procedure_names

    subroutine cache_procedure_names_from_indices(arena, indices, cache)
        type(ast_arena_t), intent(in) :: arena
        integer, allocatable, intent(in) :: indices(:)
        type(identifier_table_t), intent(inout) :: cache

        integer :: i

        if (.not. allocated(indices)) return
        if (size(indices) == 0) return

        do i = 1, size(indices)
            if (.not. arena%has_node_at(indices(i))) cycle

            select type (proc => arena%entries(indices(i))%node)
                type is (function_def_node)
                call cache_allocated_name(proc%name, cache)
                type is (subroutine_def_node)
                call cache_allocated_name(proc%name, cache)
                type is (module_procedure_node)
                call cache_module_procedure_names(proc, cache)
            class default
                cycle
            end select
        end do
    end subroutine cache_procedure_names_from_indices

    subroutine cache_module_procedure_names(proc, cache)
        type(module_procedure_node), intent(in) :: proc
        type(identifier_table_t), intent(inout) :: cache

        integer :: i
        character(len=:), allocatable :: lowered
        integer(identifier_id_kind) :: interned_id

        if (.not. allocated(proc%procedure_names)) return
        if (size(proc%procedure_names) == 0) return

        do i = 1, size(proc%procedure_names)
            lowered = to_lower(trim(proc%procedure_names(i)%s))
            if (len_trim(lowered) == 0) cycle
            interned_id = identifier_table_intern(cache, lowered)
        end do
    end subroutine cache_module_procedure_names

    subroutine cache_allocated_name(node_name, cache)
        character(len=:), allocatable, intent(in) :: node_name
        type(identifier_table_t), intent(inout) :: cache

        character(len=:), allocatable :: lowered
        integer(identifier_id_kind) :: interned_id

        if (.not. allocated(node_name)) return
        lowered = to_lower(trim(node_name))
        if (len_trim(lowered) == 0) return

        interned_id = identifier_table_intern(cache, lowered)
    end subroutine cache_allocated_name

    subroutine emit_missing_explicit_interface(errors, original_name, line, column)
        type(error_collection_t), intent(inout) :: errors
        character(len=*), intent(in) :: original_name
        integer, intent(in) :: line, column
        character(len=:), allocatable :: message
        character(len=:), allocatable :: suggestion

        message = "No explicit interface for procedure '" // trim(original_name) // &
            "'"
        suggestion = "Move the procedure into a module or contains block, " // &
            "or add an interface block"

        call errors%add_result(create_error_result( &
            message, ERROR_SEMANTIC, &
            component="semantic_analyzer", &
            context="explicit_interface_requirement", &
            suggestion=suggestion, line=line, column=column, end_line=line, &
            end_column=column + 1))
    end subroutine emit_missing_explicit_interface

end module semantic_explicit_interface_checker
