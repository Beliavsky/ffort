module parser_if_body_module
    ! Parser module for IF construct body statements
    !
    ! This module handles parsing statements within IF/THEN/ELSE/ELSEIF blocks.
    ! It detects block terminators (ELSEIF, ELSE, ENDIF, END IF) and parses
    ! individual statements within the body.
    !
    ! ISO/IEC 1539-1:2018 Section 11.1.8.1 specifies IF construct syntax.
    use lexer_core, only: token_t, TK_KEYWORD, TK_NEWLINE, TK_IDENTIFIER, TK_NUMBER, TK_OPERATOR, &
        TK_COMMENT, TK_WHITESPACE, to_lower
    use parser_state_module, only: parser_state_t
    use parser_block_statement_utils_module, only: block_construct_start
    use parser_statement_core_module, only: statement_callbacks_t, &
        find_statement_end, &
        extend_if_statement_end, extend_do_statement_end, &
        extend_block_statement_end, &
        allocate_stmt_tokens_with_eof, &
        skip_whitespace_and_semicolons, &
        parse_basic_statement_core
    use ast_arena_modern, only: ast_arena_t
    use ast_nodes_core, only: assignment_node
    use parser_label_validation_module, only: validate_statement_label
    implicit none
    private

    public :: parse_if_body
    public :: is_if_body_terminator
    public :: parse_if_body_statement

contains

    ! Parse if/elseif/else body statements
    recursive function parse_if_body(parser, arena, parent_index, callbacks) result(body_indices)
        type(parser_state_t), intent(inout) :: parser
        type(ast_arena_t), intent(inout) :: arena
        integer, intent(in), optional :: parent_index
        type(statement_callbacks_t), intent(in) :: callbacks
        integer, allocatable :: body_indices(:)
        type(token_t) :: token
        integer :: stmt_count

        allocate (body_indices(0))
        stmt_count = 0

        block
            integer :: safety_counter

            safety_counter = 0
            do while (.not. parser%is_at_end() .and. safety_counter < 10000)
                safety_counter = safety_counter + 1

                call skip_whitespace_and_semicolons(parser)
                if (parser%current_token > size(parser%tokens)) exit

                token = parser%peek()
                if (is_if_body_terminator(parser, token)) exit

                call parse_if_body_statement(parser, arena, parent_index, &
                    body_indices, stmt_count, callbacks)
            end do
        end block

    end function parse_if_body

    logical function is_if_body_terminator(parser, token)
        type(parser_state_t), intent(inout) :: parser
        type(token_t), intent(in) :: token
        character(len=:), allocatable :: keyword_text
        type(token_t) :: lookahead
        integer :: lookahead_pos, construct_pos

        is_if_body_terminator = .false.

        construct_pos = block_construct_start(parser%tokens, parser%current_token)
        if (construct_pos > parser%current_token) return
        if (token%kind /= TK_KEYWORD) return

        keyword_text = to_lower(trim(token%text))
        if (keyword_text == "elseif" .or. keyword_text == "else if" .or. &
            keyword_text == "endif" .or. keyword_text == "end if") then
            is_if_body_terminator = .true.
        else if (keyword_text == "else") then
            ! Standalone else is always a terminator (else or else if)
            is_if_body_terminator = .true.
        else if (keyword_text == "end") then
            lookahead_pos = parser%current_token + 1
            do while (lookahead_pos <= size(parser%tokens))
                lookahead = parser%tokens(lookahead_pos)
                if (lookahead%kind == TK_WHITESPACE .or. &
                    lookahead%kind == TK_NEWLINE .or. &
                    lookahead%kind == TK_COMMENT) then
                    lookahead_pos = lookahead_pos + 1
                    cycle
                end if
                exit
            end do
            if (lookahead_pos <= size(parser%tokens)) then
                lookahead = parser%tokens(lookahead_pos)
                if (lookahead%kind == TK_KEYWORD .and. &
                    to_lower(trim(lookahead%text)) == "if") then
                    is_if_body_terminator = .true.
                end if
            end if
        end if
    end function is_if_body_terminator

    recursive subroutine parse_if_body_statement(parser, arena, parent_index, body_indices, &
            stmt_count, callbacks)
        use ast_nodes_conditional, only: if_node
        use ast_nodes_transfer, only: return_node, goto_node
        use ast_nodes_procedure, only: subroutine_call_node
        type(parser_state_t), intent(inout) :: parser
        type(ast_arena_t), intent(inout) :: arena
        integer, intent(in), optional :: parent_index
        integer, allocatable, intent(inout) :: body_indices(:)
        integer, intent(inout) :: stmt_count
        type(statement_callbacks_t), intent(in) :: callbacks

        type(token_t), allocatable, target :: stmt_tokens(:)
        type(token_t) :: first_stmt_token
        integer, allocatable :: stmt_indices(:)
        integer :: consumed_tokens, k
        integer :: stmt_end, last_token_index, construct_pos, start, name_pos, follower_pos, action_index
        logical :: labeled_block
        character(len=:), allocatable :: scalar_assignment_label, inline_return_label, scalar_draw_label, label_error

        labeled_block = .false.
        start = parser%current_token
        stmt_end = find_statement_end(parser%tokens, start)
        ! The common statement parser wants the assignment keyword/name first.
        ! Only detach prefixes of the concrete "label name =" and
        ! "label FORMAT (" and "label IF (...) RETURN" shapes. Other labeled
        ! statements stay unchanged.
        if (parser%tokens(start)%kind == TK_NUMBER) then
            name_pos = next_nonspace(start + 1)
            if (name_pos <= stmt_end) then
                follower_pos = next_nonspace(name_pos + 1)
                if (follower_pos <= stmt_end) then
                    associate(label => parser%tokens(start), name => parser%tokens(name_pos), &
                              follower => parser%tokens(follower_pos))
                    if ((name%kind == TK_IDENTIFIER .or. name%kind == TK_KEYWORD) .and. &
                        label%line == name%line .and. label%physical_line == name%physical_line .and. &
                        name%column > label%column + len(label%text)) then
                        if (follower%kind == TK_OPERATOR .and. follower%text == '=') then
                            if (validate_statement_label(label%text, label_error)) then
                                scalar_assignment_label = label%text
                                parser%current_token = name_pos
                            end if
                        else if (name%kind == TK_KEYWORD .and. to_lower(name%text) == 'call' .and. &
                                 to_lower(follower%text) == 'random_number' .and. &
                                 follower%physical_line == name%physical_line) then
                            if (validate_statement_label(label%text, label_error)) then
                                scalar_draw_label = label%text
                                parser%current_token = name_pos
                            end if
                        else if (name%kind == TK_KEYWORD .and. to_lower(name%text) == 'if' .and. &
                                 follower%text == '(') then
                            if (ends_in_supported_if(follower_pos, name%physical_line, labeled_block)) then
                                if (validate_statement_label(label%text, label_error)) then
                                    inline_return_label = label%text
                                    parser%current_token = name_pos
                                end if
                            end if
                        else if (name%kind == TK_KEYWORD .and. to_lower(name%text) == 'format' .and. &
                                 follower%text == '(') then
                            if (validate_statement_label(label%text, label_error)) parser%current_token = name_pos
                        end if
                    end if
                    end associate
                end if
            end if
        end if
        ! A named opener begins with an identifier, but still owns its entire DO.
        stmt_end = extend_do_statement_end(parser%tokens, parser%current_token, stmt_end)
        ! A named BLOCK also owns a complete construct, not just its header.
        construct_pos = block_construct_start(parser%tokens, parser%current_token)
        if (construct_pos > 0) then
            if (to_lower(parser%tokens(construct_pos)%text) == "block") then
                stmt_end = extend_block_statement_end(parser%tokens, construct_pos, &
                    stmt_end)
                parser%current_token = construct_pos
            end if
        end if
        first_stmt_token = parser%tokens(parser%current_token)
        if (first_stmt_token%kind == TK_KEYWORD) then
            if (to_lower(first_stmt_token%text) == "if") then
                stmt_end = extend_if_statement_end(parser%tokens, &
                    parser%current_token, &
                    stmt_end)
            else if (to_lower(trim(first_stmt_token%text)) == "do") then
                ! A loop is handed over whole, the way a block `if` already
                ! is. Taking only its header left the body and `end do` to be
                ! parsed as loose statements, which desynchronised on nesting.
                stmt_end = extend_do_statement_end(parser%tokens, &
                    parser%current_token, &
                    stmt_end)
            else if (to_lower(trim(first_stmt_token%text)) == "block") then
                ! And a BLOCK construct, for the same reason.
                stmt_end = extend_block_statement_end(parser%tokens, &
                    parser%current_token, &
                    stmt_end)
            end if
        end if
        if (stmt_end < parser%current_token) then
            stmt_end = parser%current_token
        end if

        if (stmt_end - parser%current_token + 1 <= 0) return

        call allocate_stmt_tokens_with_eof(stmt_tokens, parser%tokens, &
            parser%current_token, stmt_end)
        last_token_index = stmt_end
        stmt_tokens(stmt_end - parser%current_token + 2)%line = &
            parser%tokens(last_token_index)%line
        stmt_tokens(stmt_end - parser%current_token + 2)%column = &
            parser%tokens(last_token_index)%column + 1

        if (present(parent_index)) then
            stmt_indices = parse_basic_statement_core(stmt_tokens, arena, &
                parent_index=parent_index, &
                callbacks=callbacks, &
                consumed_count=consumed_tokens, parent_parser=parser)
        else
            stmt_indices = parse_basic_statement_core(stmt_tokens, arena, &
                callbacks=callbacks, &
                consumed_count=consumed_tokens, parent_parser=parser)
        end if

        if (allocated(stmt_indices) .and. size(stmt_indices) > 0) then
            do k = 1, size(stmt_indices)
                if (stmt_indices(k) > 0) then
                    if (allocated(scalar_assignment_label)) then
                        if (size(stmt_indices) == 1 .and. arena%has_node_at(stmt_indices(k))) then
                            select type (node => arena%entries(stmt_indices(k))%node)
                            type is (assignment_node)
                                if (.not. node%is_keyword_argument) node%stmt_label = scalar_assignment_label
                            end select
                        end if
                    end if
                    if (allocated(scalar_draw_label)) then
                        if (size(stmt_indices) == 1 .and. arena%has_node_at(stmt_indices(k))) then
                            select type (node => arena%entries(stmt_indices(k))%node)
                            type is (subroutine_call_node)
                                if (to_lower(node%name) == 'random_number') node%stmt_label = scalar_draw_label
                            end select
                        end if
                    end if
                    if (allocated(inline_return_label)) then
                        if (size(stmt_indices) == 1 .and. arena%has_node_at(stmt_indices(k))) then
                            select type (node => arena%entries(stmt_indices(k))%node)
                            type is (if_node)
                                if (labeled_block) node%stmt_label = inline_return_label
                                if (.not. labeled_block .and. allocated(node%then_body_indices)) then
                                    if (size(node%then_body_indices) == 1) then
                                        action_index = node%then_body_indices(1)
                                        if (arena%has_node_at(action_index)) then
                                            select type (action => arena%entries(action_index)%node)
                                            type is (return_node)
                                                node%stmt_label = inline_return_label
                                            type is (goto_node)
                                                if (allocated(action%label) .and. action%selector_index == 0) &
                                                    node%stmt_label = inline_return_label
                                            end select
                                        end if
                                    end if
                                end if
                            end select
                        end if
                    end if
                    body_indices = [body_indices, stmt_indices(k)]
                    stmt_count = stmt_count + 1
                end if
            end do
        end if

        parser%current_token = stmt_end + 1

        block
            type(token_t), allocatable, target :: temp(:)
            call move_alloc(stmt_tokens, temp)
        end block
    contains
        logical function ends_in_supported_if(first, physical, is_block) result(ok)
            integer, intent(in) :: first, physical
            logical, intent(out) :: is_block
            integer :: pos, depth, action
            ok = .false.
            is_block = .false.
            depth = 0
            do pos = first, stmt_end
                associate(t => parser%tokens(pos))
                if (t%physical_line /= physical .or. t%kind == TK_COMMENT .or. t%kind == TK_NEWLINE) return
                if (t%kind /= TK_OPERATOR) cycle
                if (t%text == '(') depth = depth + 1
                if (t%text /= ')') cycle
                depth = depth - 1
                if (depth /= 0) cycle
                action = next_nonspace(pos + 1)
                if (action > stmt_end) return
                if (parser%tokens(action)%physical_line /= physical .or. &
                    parser%tokens(action)%kind /= TK_KEYWORD) return
                select case (to_lower(parser%tokens(action)%text))
                case ('return')
                    action = next_nonspace(action + 1)
                case ('then')
                    action = next_nonspace(action + 1)
                    if (action <= stmt_end) then
                        select case (parser%tokens(action)%kind)
                        case (TK_COMMENT, TK_NEWLINE)
                        case default
                            return
                        end select
                    end if
                    is_block = .true.
                    ok = .true.
                    return
                case ('go', 'goto')
                    if (to_lower(parser%tokens(action)%text) == 'go') then
                        action = next_nonspace(action + 1)
                        if (action > stmt_end) return
                        if (to_lower(parser%tokens(action)%text) /= 'to') return
                    end if
                    action = next_nonspace(action + 1)
                    if (action > stmt_end) return
                    if (parser%tokens(action)%kind /= TK_NUMBER) return
                    if (parser%tokens(action)%physical_line /= physical) return
                    if (.not. validate_statement_label(parser%tokens(action)%text, label_error)) return
                    action = next_nonspace(action + 1)
                case default
                    return
                end select
                if (action <= stmt_end) then
                    if (parser%tokens(action)%kind /= TK_COMMENT) return
                end if
                ok = .true.
                return
                end associate
            end do
        end function ends_in_supported_if

        integer function next_nonspace(first) result(pos)
            integer, intent(in) :: first
            pos = first
            do while (pos <= stmt_end)
                if (parser%tokens(pos)%kind /= TK_WHITESPACE) exit
                pos = pos + 1
            end do
        end function next_nonspace
    end subroutine parse_if_body_statement

end module parser_if_body_module
