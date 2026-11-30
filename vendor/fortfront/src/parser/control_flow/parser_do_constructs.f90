! WHILE header keyword matching also preserves case-insensitive Fortran syntax.
! DO keyword boundaries are compared case-insensitively in the included bodies.
! Nested SELECT bodies are dispatched on the parent token stream.
module parser_do_constructs_module
    ! Parser module for DO constructs (do loops, do while)
    use lexer_core, only: token_t, TK_EOF, TK_IDENTIFIER, TK_OPERATOR, TK_KEYWORD, &
        TK_NEWLINE, TK_COMMENT, TK_WHITESPACE, TK_NUMBER, to_lower
    use parser_state_module, only: parser_state_t
    use parser_keyword_disambiguation_module, only: keyword_should_parse_as_identifier
    use parser_expressions_module, only: parse_logical_or
    use ast_arena_modern, only: ast_arena_t, link_children_to_parent
    use ast_nodes_loops, only: do_loop_node, do_while_node
    use ast_nodes_transfer, only: continue_node
    use ast_nodes_core      , only: assignment_node
    use parser_label_validation_module, only: validate_statement_label
    use ast_factory_control, only: push_do_loop, push_do_while
    use parser_if_constructs_module, only: parse_if, register_parse_do_loop
    use parser_statement_callbacks_module, only: register_fallback_do_parser, &
        register_fallback_if_parser, register_fallback_block_parser, &
        register_fallback_select_parsers, register_fallback_forall_parser, register_fallback_where_parser
    use parser_select_constructs_module, only: parse_select_case, parse_select_type, &
        parse_select_rank
    use parser_array_constructs_module, only: parse_where_construct, parse_associate, &
        parse_block_construct
    use parser_forall_module, only: parse_forall
    use parser_do_concurrent_locality_module, only: &
        parse_do_concurrent_locality_specs
    use parser_statement_core_module, only: parse_basic_statement_core, &
        statement_callbacks_t, &
        null_statement_callbacks, &
        find_statement_end, extend_block_statement_end
    use parser_block_statement_utils_module, only: block_construct_start, &
        include_end_construct_name
    use parser_trailing_comment_module, only: capture_trailing_comment
    implicit none
    private

    type :: do_loop_control_t
        character(len=:), allocatable :: var_name
        character(len=:), allocatable :: type_spec
        integer :: start_index = 0
        integer :: end_index = 0
        integer :: step_index = 0
    end type do_loop_control_t

    logical, save :: if_hooks_initialized = .false.

    public :: parse_do_loop, parse_do_while, parse_do_while_from_do
    public :: ensure_if_do_registration

contains

    subroutine consume_end_do(parser, loop_label)
        type(parser_state_t), intent(inout) :: parser
        character(len=*), intent(in), optional :: loop_label
        type(token_t) :: token
        integer :: next_index

        token = parser%peek()
        if (token%kind /= TK_KEYWORD) return
        select case (to_lower(trim(token%text)))
        case ("enddo", "end do")
            token = parser%consume()
        case ("end")
            next_index = skip_trivia_tokens(parser%tokens, parser%current_token + 1)
            if (next_index > size(parser%tokens)) return
            if (to_lower(trim(parser%tokens(next_index)%text)) /= "do") return
            do while (parser%current_token <= next_index)
                token = parser%consume()
            end do
        case default
            return
        end select

        ! A construct name belongs to this END DO statement, never to a later
        ! statement. Skip horizontal whitespace only before checking the name.
        do while (.not. parser%is_at_end())
            token = parser%peek()
            if (token%kind /= TK_WHITESPACE) exit
            token = parser%consume()
        end do
        token = parser%peek()
        if (token%kind == TK_IDENTIFIER) then
            token = parser%consume()
            if (present(loop_label)) then
                if (to_lower(trim(token%text)) == to_lower(trim(loop_label))) return
                call parser%error_at_token('END DO name "'//trim(token%text)// &
                    '" does not match construct "'//trim(loop_label)//'"', token)
            else
                call parser%error_at_token( &
                    'END DO name requires a named DO construct', token)
            end if
        else if (present(loop_label)) then
            call parser%error_at_token( &
                'END DO requires construct name "'//trim(loop_label)//'"', token)
        end if
    end subroutine consume_end_do

    ! Preserve a direct numeric CONTINUE, assignment or FORMAT label on a
    ! DO-body statement, without consuming other numeric prefixes.
    subroutine locate_labeled_do_continue(tokens, first, last, label)
        type(token_t), intent(in) :: tokens(:)
        integer, intent(inout) :: first
        integer, intent(in) :: last
        character(len=:), allocatable, intent(out) :: label
        character(len=:), allocatable :: label_error
        integer :: at, j

        if (tokens(first)%kind /= TK_NUMBER) return
        at = first + 1
        do while (at <= last)
            if (tokens(at)%kind /= TK_WHITESPACE) exit
            at = at + 1
        end do
        if (at > last) return
        if (tokens(at)%kind /= TK_KEYWORD .and. tokens(at)%kind /= TK_IDENTIFIER) return
        if (tokens(first)%line /= tokens(at)%line .or. &
            tokens(first)%physical_line /= tokens(at)%physical_line) return
        if (tokens(at)%column <= tokens(first)%column + len(tokens(first)%text)) return
        j = at + 1
        do while (j <= last)
            if (tokens(j)%kind /= TK_WHITESPACE) exit
            j = j + 1
        end do
        if (j <= last) then
            if (to_lower(tokens(at)%text) == 'format' .and. &
                tokens(j)%kind == TK_OPERATOR .and. tokens(j)%text == '(') then
                ! Independent FORMAT verification uses the original label token.
                if (.not. validate_statement_label(tokens(first)%text, label_error)) return
                label = tokens(first)%text
                first = at
                return
            end if
            if (tokens(j)%kind /= TK_OPERATOR .or. tokens(j)%text /= '=') then
                if (tokens(at)%kind /= TK_KEYWORD .or. to_lower(tokens(at)%text) /= 'continue') return
                do j = at + 1, last
                    select case (tokens(j)%kind)
                    case (TK_WHITESPACE, TK_COMMENT, TK_EOF, TK_NEWLINE)
                        cycle
                    case default
                        return
                    end select
                end do
            else
                if (tokens(j)%line /= tokens(at)%line .or. &
                    tokens(j)%physical_line /= tokens(at)%physical_line) return
            end if
        else
            if (tokens(at)%kind /= TK_KEYWORD .or. to_lower(tokens(at)%text) /= 'continue') return
        end if
        if (.not. validate_statement_label(tokens(first)%text, label_error)) return
        label = tokens(first)%text
        first = at
    end subroutine locate_labeled_do_continue

    subroutine attach_labeled_do_continue(arena, indices, label)
        type(ast_arena_t), intent(inout) :: arena
        integer, intent(in) :: indices(:)
        character(len=*), intent(in) :: label

        if (size(indices) /= 1) return
        if (.not. arena%has_node_at(indices(1))) return
        select type (stmt => arena%entries(indices(1))%node)
        type is (continue_node)
            stmt%stmt_label = label
        type is (assignment_node)
            if (.not. stmt%is_keyword_argument) stmt%stmt_label = label
        end select
    end subroutine attach_labeled_do_continue

    include 'parser_do_constructs_part1.inc'
    include 'parser_do_constructs_part2.inc'

end module parser_do_constructs_module
