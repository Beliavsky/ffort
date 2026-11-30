! SPDX-License-Identifier: MIT
! Deliberately bounded syntax contract. Every token must be consumed.
module fi_parser
    use, intrinsic :: iso_fortran_env, only: int64, real32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use fi_ir
    use fi_limits, only: max_source_bytes, max_combined_source_bytes, max_tokens, max_combined_tokens, &
                         max_access_names, max_only_names
    use fi_runtime, only: execute_program, evaluate_constant, evaluate_constant_array, evaluate_constant_shape, &
                          validate_print_format, allows_empty_stdout_format, fixed_external_format_unit, cache_record_parameter
    implicit none
    private
    public :: parse_subset, validate_source_lexically
    public :: private_abstract_signature_t, scan_private_abstract_signatures, scalar_callback_signature
    integer,parameter :: max_private_abstract_signatures=64, max_abstract_dummies=8
    type :: private_abstract_signature_t
        character(63) :: name='', imported_kind='', inline_kind_name='', names(max_abstract_dummies)=''
        character(63) :: kinds(max_abstract_dummies)=''
        integer :: line=0,column=0,sub_line=0,sub_column=0,n=0
        integer :: inline_kind=0,inline_kind_line=0,inline_kind_column=0,inline_pr(2)=0
        logical :: inline=.false.
        integer :: typ(max_abstract_dummies)=0, direction(max_abstract_dummies)=0
        integer :: decl_line(max_abstract_dummies)=0,decl_column(max_abstract_dummies)=0
        integer :: kind_line(max_abstract_dummies)=0,kind_column(max_abstract_dummies)=0
        logical :: assumed_size(max_abstract_dummies)=.false.,assumed_shape(max_abstract_dummies)=.false.
    end type

    integer, parameter :: tk_eof=0, tk_name=1, tk_integer=2, tk_real=3, tk_string=4, tk_op=5, tk_eol=6
    integer, parameter :: max_depth=64
    integer, parameter :: max_forward_counter_scan=4096
    integer, parameter :: max_forward_compound_bounds=128
    integer, parameter :: initial_expressions=1024, initial_instructions=512, initial_named_do=32
    integer, parameter :: initial_generics=256
    ! Live CHARACTER endpoint copies across all nested SELECT statements.
    integer, parameter :: max_case_cache_bytes=16*1024*1024
    type :: token_t
        character(:), allocatable :: text, raw
        integer :: kind=0, line=1, column=1
        logical :: character_continued=.false.
    end type
    integer,parameter :: max_format_labels=128,max_format_references=512,max_labeled_format_bytes=2048
    type :: format_label_t
        integer :: label=0, scope=0, line=0, column=0
        character(:),allocatable :: body
    end type
    type :: parser_t
        integer :: where_assignment_mask=0
        type(format_label_t) :: labeled_formats(max_format_labels)
        integer :: format_count=0, format_ref_count=0
        integer :: format_refs(max_format_references)=0, format_pcs(max_format_references)=0
        type(token_t), allocatable :: tokens(:)
        integer :: n=0, p=1, depth=0, block_depth=0
        integer :: token_limit=max_tokens
        integer :: record_parameter_type=0, bound_declaration_symbol=0
        integer :: compound_bound_start=0, n_forward_compound_bounds=0
        integer :: pending_flat_result_shape=0
        integer :: forward_compound_root(max_forward_compound_bounds)=0
        integer :: forward_compound_owner(max_forward_compound_bounds)=0
        integer :: abstract_signature_count=0
        logical :: new_record_matrix_size_bound=.false.
        logical :: nested_output_parse=.false., record_gather_rhs=.false., record_gather_operator_rhs=.false.
        logical :: integer_projection_parse=.false., record_gather_call_parse=.false.
        logical :: new_mixed_record_size_bound=.false.
        integer :: case_cache_bytes=0, select_depth=0
        integer :: active_do(max_depth)=0, active_do_entry(max_depth)=0
        character(63) :: active_do_name(max_depth)=""
        integer :: constructor_depth=0, constructor_owners(max_constructor_do_depth)=0
        integer :: constructor_symbols(max_constructor_do_depth)=0
        character(63) :: constructor_names(max_constructor_do_depth)=""
        integer :: lexical_block=0
        integer :: scope=0, named_do_count=0
        logical :: main_default_implicit=.true., procedure_body_implicit_locals=.false.
        logical :: forward_constructor_context=.false.
        logical :: main_matrix_metric_rhs=.false.
        integer :: pending_constructor_count=0
        integer,allocatable :: pending_constructor_declaration(:)
        integer,allocatable :: named_do_scope(:), named_do_lexical(:)
        character(63),allocatable :: named_do_names(:)
        character(63), allocatable :: public_names(:,:), private_names(:,:)
        integer :: n_public(max_modules)=0, n_private(max_modules)=0
        logical :: default_access_set(max_modules)=.false.
        integer :: body_start(max_procedures)=0, body_end(max_procedures)=0
        type(program_t) :: prog
        type(diagnostic_t) :: diag
    end type
contains
    subroutine parse_subset(source, prog, diag, file_start_lines, allow_combined_source)
        character(*), intent(in) :: source
        type(program_t), intent(out) :: prog
        type(diagnostic_t), intent(out) :: diag
        type(parser_t) :: p
        integer,intent(in),optional::file_start_lines(:)
        logical,intent(in),optional::allow_combined_source
        integer::unit_first,byte_cap,main_end_token,ext_first
        type(instruction_t), allocatable :: initializers(:),final_code(:)
        type(expr_t),allocatable::final_expressions(:)
        integer :: typ, main_start, main_end, program_end, f, k, j, ninit, ios, main_end_label
        byte_cap=max_source_bytes
        if(present(allow_combined_source))then
            if(allow_combined_source)then
                if(.not.present(file_start_lines))then
                    call fail(diag,'Combined source requires a multi-file boundary map');return
                end if
                if(size(file_start_lines)<2.or.size(file_start_lines)>64)then
                    call fail(diag,'Combined source requires a multi-file boundary map');return
                end if
                byte_cap=max_combined_source_bytes
                if(len(source,kind=int64)<=int(byte_cap,int64))then
                    call validate_combined_source(source,file_start_lines,diag)
                    if(diag%code/=0)return
                    p%token_limit=max_combined_tokens
                end if
            end if
        end if
        call lex(source,p,byte_cap)
        if(p%diag%code/=0) then
            diag=p%diag; return
        end if
        allocate(p%prog%blocks(max_blocks),p%prog%symbols(max_symbols),p%pending_constructor_declaration(max_symbols), &
                 p%prog%expressions(initial_expressions),p%prog%code(initial_instructions), &
                 p%prog%procedures(max_procedures),p%prog%generics(min(initial_generics,max_generics)), &
                 p%prog%only_names(max_only_names,size(p%prog%uses)), &
                 p%public_names(max_access_names,max_modules),p%private_names(max_access_names,max_modules), &
                 p%named_do_scope(initial_named_do),p%named_do_lexical(initial_named_do),p%named_do_names(initial_named_do),stat=ios)
        if(ios/=0) then
            call fail(diag,'Unable to allocate parser metadata storage');return
        end if
        p%pending_constructor_declaration=0
        p%prog%only_names='';p%public_names='';p%private_names=''
        p%named_do_scope=0;p%named_do_lexical=0;p%named_do_names=''
        call skip_lines(p)
        ! Complete each top-level unit in the supplied order. A file of
        ! external procedures need not be last among the dependencies.
        do while(p%diag%code==0)
            ext_first=p%p
            if(peek(p)=='module')then
                call module_specification(p)
            else if(standalone_external_unit_start(p))then
                call procedure_specification(p,0,standalone=.true.)
            else
                exit
            end if
            if(present(file_start_lines))call check_unit_file(p,ext_first,p%p-1,file_start_lines)
        end do
        if(p%diag%code/=0)then
            diag=p%diag;return
        end if
        unit_first=p%p
        p%scope=0
        if(take(p,'program')) then
            call read_name(p,p%prog%name)
            if(any(p%prog%modules==p%prog%name)) call error(p,'PROGRAM name conflicts with a module')
            do j=1,p%prog%np
                if(standalone_external_procedure(p%prog%procedures(j)).and.p%prog%procedures(j)%name==p%prog%name) &
                    call error(p,'PROGRAM name conflicts with a standalone external subroutine')
            end do
            call finish_line(p)
        end if
        if(len_trim(p%prog%name)==0.and.p%prog%np>0)then
            if(any(p%prog%procedures(:p%prog%np)%module_name==standalone_external_origin)) &
                call error(p,'Standalone external procedures require one named main PROGRAM')
        end if
        do while(peek(p)=='use'.and.p%diag%code==0)
            call use_statement(p)
        end do
        if(p%diag%code==0)then
            if(.not.valid_public_procedure_exports(p%prog)) &
                call error(p,'PUBLIC procedure re-export requires a unique direct original and nonconflicting consumer')
        end if
        if(take(p,'implicit')) then
            p%main_default_implicit=.false.
            call expect(p,'none'); call finish_line(p)
        end if
        do while(p%diag%code==0)
            if(p%tokens(p%p+1)%text==':')exit
            if(peek(p)=='common'.and.(p%tokens(p%p+1)%kind==tk_name.or. &
                p%tokens(p%p+1)%text=='/'.or.p%tokens(p%p+1)%text=='//'))then
                call declare_blank_common(p)
                cycle
            end if
            if(peek(p)=='interface'.and.p%tokens(p%p+1)%kind==tk_eol)then
                call declare_main_external_interface(p)
                cycle
            end if
            if(bare_external_start(p))then
                call declare_legacy_callback_external(p,0)
                cycle
            end if
            typ=declaration_type(p); if(typ==0) exit
            if(typed_external_function_declaration(p))then
                call declare_typed_external_function(p,typ)
            else
                call declaration(p,typ)
            end if
        end do
        call parse_main_statement_functions(p)
        if(p%diag%code==0)then
            if(p%pending_constructor_count/=0) &
                call error(p,'Constructor implied-DO forward declaration was not completed')
        end if
        if(p%diag%code==0.and.p%prog%nc>0)then
            if(any(p%prog%symbols(:p%prog%ns)%intentless_vector.and. &
                   .not.p%prog%symbols(:p%prog%ns)%readonly_explicit_function)) &
                call error(p,'Intentless DIMENSION vectors do not admit MAIN declaration initializers')
            if(any(p%prog%symbols(:p%prog%ns)%intentless_scalar)) &
                call error(p,'Scalar dummies without INTENT do not admit executable MAIN declaration initializers')
        end if
        ninit=p%prog%nc
        allocate(initializers(ninit),stat=ios)
        if(ios/=0)then
            call fail(diag,'Unable to allocate parser initializer instruction storage');return
        end if
        initializers=p%prog%code(:ninit);p%prog%nc=0
        main_start=p%p; main_end=0; program_end=0;main_end_label=0
        do k=main_start,p%n-1
            if(k>1) then
                if(p%tokens(k-1)%kind/=tk_eol) cycle
            end if
            if(p%tokens(k+1)%text==':')cycle
            if(p%tokens(k)%text=='contains') then
                main_end=k; p%p=k+1; call finish_line(p)
                do while(p%diag%code==0.and.procedure_start(p))
                    call procedure_specification(p,0,main_host=.true.)
                end do
                program_end=p%p; exit
            end if
            if(p%tokens(k)%text=='end') then
                if(p%tokens(k+1)%kind==tk_eol.or.p%tokens(k+1)%text=='program') then
                    main_end=k; program_end=k; exit
                end if
            end if
            if(main_labeled_end(p,k))then
                main_end=k;program_end=k+1;p%p=k
                call numeric_statement_label(p,main_end_label)
                if(p%diag%code/=0)exit
                if(p%tokens(k+1)%column<=p%tokens(k)%column+len(p%tokens(k)%text)) &
                    call error(p,'Statement label requires whitespace before END PROGRAM')
                exit
            end if
        end do
        if(main_end==0) call error(p,'Expected END PROGRAM')
        p%p=program_end
        if(p%p<1) p%p=1
        p%prog%end_line=p%tokens(p%p)%line; p%prog%end_column=p%tokens(p%p)%column
        call expect(p,'end')
        if(take(p,'program')) then
            if(p%tokens(p%p)%kind==tk_name) then
                if(len_trim(p%prog%name)==0) call error(p,'Named END PROGRAM requires a PROGRAM statement')
                if(peek(p)/=trim(p%prog%name)) call error(p,'END PROGRAM name does not match PROGRAM')
                p%p=p%p+1
            end if
        end if
        call finish_line(p)
        main_end_token=p%p-1
        if(present(file_start_lines))call check_unit_file(p,unit_first,main_end_token,file_start_lines)
        do while(standalone_external_unit_start(p).and.p%diag%code==0)
            if(len_trim(p%prog%name)==0)then
                call error(p,'Standalone external procedures require one named main PROGRAM');exit
            end if
            ext_first=p%p
            call procedure_specification(p,0,standalone=.true.)
            if(present(file_start_lines))call check_unit_file(p,ext_first,p%p-1,file_start_lines)
        end do
        if(p%diag%code==0.and.p%tokens(p%p)%kind/=tk_eof) then
            if(any(p%prog%procedures(:p%prog%np)%module_name==standalone_external_origin))then
                call error(p,'Only one main PROGRAM plus supported module and external units are accepted')
            else
                call error(p,'Only modules followed by one PROGRAM unit are supported')
            end if
        end if

        ! All signatures, including internal and external procedures, exist before bodies.
        if(p%diag%code==0)call resolve_typed_external_functions(p)
        if(p%diag%code==0)call resolve_main_external_interfaces(p)
        if(p%diag%code==0)call resolve_module_external_interfaces(p)
        if(p%diag%code==0)call resolve_main_legacy_callback_externals(p)
        if(p%diag%code==0)then
            if(.not.valid_scoped_vector_interfaces(p%prog))call error(p,'Invalid scoped explicit array-valued FUNCTION interface')
        end if
        if(p%diag%code==0)then
            if(.not.valid_scoped_jacobian_layout(p%prog))call error(p,'Invalid scoped explicit SUBROUTINE interface')
        end if
        do f=1,p%prog%np
            if(p%diag%code/=0) exit
            p%scope=f; p%p=p%body_start(f)
            p%prog%procedures(f)%first=p%prog%nc+1
            p%procedure_body_implicit_locals=.true.
            call statements(p)
            p%procedure_body_implicit_locals=.false.
            if(p%diag%code/=0) exit
            if(p%p/=p%body_end(f)) call error(p,'Unexpected procedure body terminator')
            p%prog%procedures(f)%last=p%prog%nc
        end do
        if(p%diag%code==0)call classify_intentless_vectors(p)
        if(p%diag%code==0)call classify_intentless_scalars(p)
        p%scope=0; p%p=main_start; p%prog%entry_pc=p%prog%nc+1
        do j=1,ninit
            k=emit(p,initializers(j))
        end do
        ! Only the saved declaration initializers are in the MAIN entry
        ! slice so far. Close procedure-body proofs first, while validating
        ! the same initializer-only execution before lowering MAIN statements.
        if(p%diag%code==0.and.ninit>0)call resolve_open_error_labels(p)
        if(p%diag%code==0.and.ninit>0)then
            call execute_program(p%prog,p%diag)
            if(p%diag%code/=0)then
                p%diag%code=1
                p%diag%message='Invalid constant initializer: '//p%diag%message
            end if
        end if
        if(p%diag%code==0)call prepare_main_character_data(p,main_start,main_end)
        call statements(p)
        if(p%diag%code==0.and.p%p/=main_end) call error(p,'Unexpected main program terminator')
        if(p%diag%code==0.and.main_end_label/=0)then
            ! The only code at this terminal landing point is fallthrough
            ! into normal program completion.
            j=emit(p,instruction_t(op=op_continue,statement_label=main_end_label, &
                                  line=p%prog%end_line,column=p%prog%end_column))
        end if
        if(p%diag%code==0)p%p=p%n
        if(p%diag%code==0) call resolve_labeled_formats(p)
        if(p%diag%code==0) call resolve_open_error_labels(p)
        if(p%diag%code==0)then
            if(.not.valid_blank_common_layout(p%prog)) &
                call error(p,'Blank COMMON requires matching INTEGER kinds and no direct procedure/DO actual association')
        end if
        if(p%diag%code==0) call validate_pointer_uses(p)
        if(p%diag%code==0)then
            if(.not.valid_default_main_scalar_uses(p%prog)) &
                call error(p,'Default MAIN INTEGER scalars require direct assignments and standalone scalar values only')
        end if
        if(p%diag%code==0)then
            if(.not.valid_assumed_size_numeric_uses(p%prog)) &
                call error(p,'Invalid assumed-size array access: use scalar indexing or a bounded rank-one section for reading')
        end if
        if(p%diag%code==0)then
            if(.not.valid_host_optional_matrix_uses(p%prog)) &
                call error(p,'Captured OPTIONAL matrix permits PRESENT and direct whole-array assignment only')
        end if
        if(p%diag%code==0) call validate_calls(p)
        if(p%diag%code==0.and.allocated(p%prog%scoped_vector_interfaces))then
            do j=1,p%prog%ne
                associate(e=>p%prog%expressions(j))
                if(e%kind/=ex_user_call.or.e%symbol<=0.or.e%symbol>p%prog%np)cycle
                if(scoped_vector_interface_name(p%prog,e%scope,p%prog%procedures(e%symbol)%name)==0)cycle
                if(.not.scoped_vector_function_call(p%prog,e))then
                    call fail(p%diag,'Scoped array-valued FUNCTION requires a closed read-only result body',e%line,e%column)
                    exit
                end if
                end associate
            end do
        end if
        if(p%diag%code==0)then
            if(.not.valid_intentless_vectors(p%prog)) &
                call error(p,'Intentless DIMENSION vector requires a checked leaf and direct private whole-array CALL')
        end if
        if(p%diag%code==0)then
            if(.not.valid_intentless_scalars(p%prog))then
                if(any(p%prog%symbols(:p%prog%ns)%intentless_scalar.and. &
                       p%prog%symbols(:p%prog%ns)%intentless_effect==3))then
                    call error(p,'Scalar dummy without INTENT requires checked private actuals; a writable FUNCTION needs a standalone scalar assignment')
                else
                    call error(p,'Scalar dummy without INTENT requires a checked leaf and direct private scalar association')
                end if
            end if
        end if
        if(p%diag%code==0)then
            if(.not.valid_standalone_dimension_metadata(p%prog)) &
                call error(p,'Invalid standalone DIMENSION metadata')
        end if
        if(p%diag%code==0)then
            if(.not.valid_implicit_procedure_metadata(p%prog)) &
                call error(p,'Invalid scoped IMPLICIT REAL map or scalar declaration metadata')
        end if
        if(p%diag%code==0)then
            if(.not.valid_callback_graph(p%prog)) &
                call error(p,'Callback graph requires checked live lexical targets, bounded arithmetic, and no writable capture overlap')
        end if
        if(p%diag%code==0)then
            if(.not.valid_component_row_uses(p%prog)) &
                call error(p,'Component rows require direct advancing output items without user calls or defined output')
        end if
        if(p%diag%code==0)then
            if(.not.valid_opaque_pointer_components(p%prog)) &
                call error(p,'Types with POINTER components are declaration-only; record values and nesting are unsupported')
        end if
        if(p%diag%code==0)then
            if(.not.valid_record_component_uses(p%prog)) &
                call error(p,'Record-array components support only allocation, SIZE/ALLOCATED inquiries and scalar field access')
        end if
        diag=p%diag
        if(diag%code==0)then
            call move_alloc(p%prog%code,final_code)
            call move_alloc(p%prog%expressions,final_expressions)
            prog=p%prog
            call move_alloc(final_code,prog%code)
            call move_alloc(final_expressions,prog%expressions)
        end if
    end subroutine

    subroutine validate_source_lexically(source,diag)
        character(*),intent(in)::source
        type(diagnostic_t),intent(out)::diag
        type(parser_t)::p
        call lex(source,p)
        diag=p%diag
    end subroutine
    subroutine validate_combined_source(source,starts,diag)
        character(*),intent(in)::source
        integer,intent(in)::starts(:)
        type(diagnostic_t),intent(inout)::diag
        integer::i,k,line,first
        character(32)::limit_text
        if(starts(1)/=1.or.any(starts(2:)<=starts(:size(starts)-1)))then
            call fail(diag,'Invalid source file boundary map');return
        end if
        ! File-start lines are positions after the loader's synthetic LF.
        ! Charge it to the bundle, not to the preceding file's byte span.
        first=1;line=1;k=2
        do i=1,len(source)
            if(source(i:i)/=achar(10))cycle
            line=line+1
            if(line/=starts(k))cycle
            if(i-first>max_source_bytes)exit
            ! Lex each constituent independently, excluding the inserted LF.
            ! In particular its synthetic final separator and EOF still count,
            ! and a continuation cannot use source tokens from the next file.
            call validate_source_lexically(source(first:i-1),diag)
            if(diag%code/=0)then
                if(diag%line>0)diag%line=diag%line+starts(k-1)-1
                return
            end if
            first=i+1;k=k+1
            if(k>size(starts))then
                if(len(source)-first+1>max_source_bytes)exit
                call validate_source_lexically(source(first:),diag)
                if(diag%line>0)diag%line=diag%line+starts(k-1)-1
                return
            end if
        end do
        if(i>len(source))then
            call fail(diag,'Invalid source file boundary map');return
        end if
        write(limit_text,'(i0)')max_source_bytes
        call fail(diag,'Source file exceeds '//trim(limit_text)//'-byte limit')
    end subroutine
    subroutine check_unit_file(p,first,last,starts)
        type(parser_t),intent(inout)::p
        integer,intent(in)::first,last,starts(:)
        integer::k,finish
        if(p%diag%code/=0)return
        if(size(starts)<1.or.size(starts)>64)then
            call fail(p%diag,'Invalid source file boundary map');return
        end if
        if(starts(1)/=1)then
            call fail(p%diag,'Invalid source file boundary map');return
        end if
        do k=2,size(starts)
            if(starts(k)<=starts(k-1))then
                call fail(p%diag,'Invalid source file boundary map');return
            end if
        end do
        finish=min(last,p%n)
        do while(finish>=first)
            if(p%tokens(finish)%kind/=tk_eol.and.p%tokens(finish)%kind/=tk_eof)exit
            finish=finish-1
        end do
        if(finish<first)return
        do k=2,size(starts)
            if(p%tokens(first)%line<starts(k).and.p%tokens(finish)%line>=starts(k))then
                call fail(p%diag,'Program unit crosses a source file boundary',starts(k),1);return
            end if
        end do
    end subroutine

    ! Inspect only the restricted literal-kind type prefix, never a mutable
    ! declaration or a token inside a body. The normal procedure scanner owns
    ! source structure and independently rejects a nonmatching result.
    integer function typed_external_type_end(p) result(j)
        type(parser_t),intent(in)::p
        integer::t,k
        j=0;t=type_name(peek(p))
        if(t/=ty_integer.and.t/=ty_real.and.t/=ty_logical.and.t/=ty_complex.and.t/=ty_character)return
        k=p%p+1
        if(k>=p%n)return
        if(p%tokens(k)%text=='(')then
            k=k+1
            if(k+4>=p%n)return
            if(t==ty_character)then
                if(p%tokens(k)%text=='len'.and.p%tokens(k+1)%text=='=')k=k+2
            else
                if(p%tokens(k)%text=='kind'.and.p%tokens(k+1)%text=='=')k=k+2
            end if
            if(p%tokens(k)%kind/=tk_integer)return
            if(p%tokens(k+1)%text/=')')return
            k=k+2
        end if
        j=k
    end function

    logical function standalone_external_unit_start(p) result(ok)
        type(parser_t),intent(in)::p
        integer::k
        ok=.false.
        if(p%diag%code/=0.or.p%p+1>=p%n)return
        if(peek(p)=='subroutine'.or.peek(p)=='function')then
            ok=p%tokens(p%p+1)%kind==tk_name
            return
        end if
        if((peek(p)=='pure'.or.peek(p)=='recursive').and.p%p+2<=p%n)then
            ok=p%tokens(p%p+1)%text=='subroutine'.and.p%tokens(p%p+2)%kind==tk_name
            return
        end if
        k=typed_external_type_end(p)
        if(k==0.or.k+1>=p%n)return
        ok=p%tokens(k)%text=='function'.and.p%tokens(k+1)%kind==tk_name
    end function

    logical function typed_external_function_declaration(p) result(ok)
        type(parser_t),intent(in)::p
        integer::k
        ok=.false.;k=typed_external_type_end(p)
        if(k==0.or.k+1>=p%n)return
        ok=p%tokens(k)%text==','.and.p%tokens(k+1)%text=='external'
    end function

    subroutine declare_typed_external_function(p,typ)
        type(parser_t),intent(inout)::p
        integer,intent(in)::typ
        type(typed_external_function_t)::row
        integer::ios
        if(p%scope/=0.or.p%lexical_block/=0.or.len_trim(p%prog%name)==0.or.p%main_default_implicit)then
            call error(p,'Typed EXTERNAL function declaration requires the named MAIN with IMPLICIT NONE');return
        end if
        row%line=p%tokens(p%p)%line;row%column=p%tokens(p%p)%column
        row%kind=4;row%typ=typ;p%p=p%p+1
        if(typ==ty_character)then
            if(take(p,'('))then
                if(take(p,'len'))call expect(p,'=')
                if(p%diag%code/=0)return
                if(p%tokens(p%p)%kind/=tk_integer.or.p%tokens(p%p)%text/='1')then
                    call error(p,'Typed EXTERNAL CHARACTER result requires default kind and literal length one');return
                end if
                p%p=p%p+1
                call expect(p,')')
            end if
        else if(take(p,'('))then
            if(take(p,'kind'))call expect(p,'=')
            if(p%diag%code/=0)return
            read(p%tokens(p%p)%text,*,iostat=ios) row%kind
            if(ios/=0.or.(row%kind/=4.and.row%kind/=8).or.(typ==ty_logical.and.row%kind/=4))then
                call error(p,'Unsupported typed EXTERNAL function result kind');return
            end if
            p%p=p%p+1
            call expect(p,')')
        end if
        if(typ==ty_complex.and.row%kind/=8)then
            call error(p,'External COMPLEX result requires KIND=8');return
        end if
        call expect(p,',');call expect(p,'external');call expect(p,'::');call read_name(p,row%name)
        call finish_line(p)
        if(p%diag%code/=0)return
        if(typed_external_function_slot(p%prog,row%name)/=0)then
            call error(p,'Duplicate typed EXTERNAL function declaration');return
        end if
        if(.not.allocated(p%prog%typed_external_functions))allocate(p%prog%typed_external_functions(0))
        if(size(p%prog%typed_external_functions)==max_typed_external_functions)then
            call error(p,'Too many typed EXTERNAL function declarations');return
        end if
        p%prog%typed_external_functions=[p%prog%typed_external_functions,row]
    end subroutine

    subroutine declare_module_external_interface(p,m,named)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        logical,optional,intent(in)::named
        type(module_external_interface_t)::row
        integer::line,col
        character(63)::group
        line=p%tokens(p%p)%line; col=p%tokens(p%p)%column
        group=''
        call expect(p,'interface')
        if(present(named))then
            if(named)call read_generic_capable_name(p,group)
        end if
        call finish_line(p)
        do
            row=module_external_interface_t(owner=m,line=line,column=col,group=group)
            call read_module_external_signature(p,m,row,0)
            if(p%diag%code/=0)return
            if(.not.allocated(p%prog%module_external_interfaces))allocate(p%prog%module_external_interfaces(0))
            if(size(p%prog%module_external_interfaces)>=max_module_external_interfaces)then
                call error(p,'Module INTERFACE prototype count exceeds the bounded table');return
            end if
            p%prog%module_external_interfaces=[p%prog%module_external_interfaces,row]
            if(peek(p)=='end')exit
        end do
        call expect(p,'end');call expect(p,'interface')
        if(p%tokens(p%p)%kind/=tk_eol)then
            if(len_trim(group)==0)then
                call error(p,'Unexpected END INTERFACE name');return
            end if
            call expect(p,trim(group))
        end if
        call finish_line(p)
        return
    end subroutine

    recursive subroutine read_module_external_signature(p,m,row,depth,allow_secondary)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        type(module_external_interface_t),intent(inout)::row
        integer,intent(in)::depth
        logical,optional,intent(in)::allow_secondary
        type(module_external_interface_t)::cb
        type(module_external_callback_t)::decl
        character(63)::name,modname,kindname,result_variable
        character(10)::category
        integer::j,d,typ,intent_code,kind_value,kind_symbol,rank,decl_rank,ios,cb_line,cb_col,charlen,attrs,attr,type_id
        integer(int64)::dims(3),decl_dims(3)
        integer::words(prototype_extent_word_count,3),decl_words(prototype_extent_word_count,3)
        row%is_recursive=take(p,'recursive')
        category=peek(p)
        if(category/='subroutine'.and.category/='function')goto 900
        row%is_function=category=='function'
        call expect(p,trim(category))
        call read_generic_capable_name(p,row%name)
        if(depth==0.and.module_external_interface_slot(p%prog,m,row%name)/=0)goto 900
        if(row%name==row%group)goto 900
        call expect(p,'(')
        do while(p%diag%code==0)
            call read_name(p,name)
            if(row%n==max_module_external_formals.or.name==row%name.or.any(row%names(:row%n)==name))goto 900
            row%n=row%n+1;row%names(row%n)=name
            if(.not.take(p,','))exit
        end do
        call expect(p,')')
        result_variable=row%name
        if(take(p,'result'))then
            if(.not.row%is_function)goto 900
            call expect(p,'(');call read_name(p,row%result_name);call expect(p,')')
            if(row%result_name==row%name.or.any(row%names(:row%n)==row%result_name))goto 900
            result_variable=row%result_name
        end if
        call finish_line(p)
        if(take(p,'use'))then
            call read_name(p,modname)
            do j=1,min(m-1,p%prog%nm)
                if(p%prog%modules(j)==modname)row%dependency=j
            end do
            if(row%dependency==0)goto 900
            call finish_line(p)
        end if
        if(peek(p)=='use'.and.present(allow_secondary))then
            if(.not.allow_secondary.or.m/=virtual_interface_owner.or.depth/=1.or.row%dependency==0)goto 900
            call expect(p,'use');call read_name(p,modname)
            do j=row%dependency+1,min(m-1,p%prog%nm)
                if(p%prog%modules(j)==modname)row%secondary_dependency=j
            end do
            if(row%secondary_dependency==0)goto 900
            call finish_line(p)
        end if
        if(take(p,'implicit'))then
            call expect(p,'none');call finish_line(p)
        end if
        do while(p%diag%code==0.and.peek(p)/='end')
            if(peek(p)=='interface')then
                if(depth>=2)goto 900
                cb_line=p%tokens(p%p)%line; cb_col=p%tokens(p%p)%column
                call expect(p,'interface');call finish_line(p)
                do
                    cb=module_external_interface_t(owner=m,line=cb_line,column=cb_col)
                    call read_module_external_signature(p,m,cb,depth+1)
                    if(p%diag%code/=0)return
                    do d=1,row%n
                        if(row%names(d)==cb%name)exit
                    end do
                    if(d>row%n)goto 900
                    if(row%types(d)/=0.or.module_external_callback_slot(row,d)/=0)goto 900
                    decl=module_external_callback_t(argument=d,dependency=cb%dependency,n=cb%n, &
                        line=cb%line,column=cb%column,is_function=cb%is_function, &
                        is_recursive=cb%is_recursive,result_name=cb%result_name)
                    decl%names=cb%names;decl%kind_names=cb%kind_names
                    decl%types=cb%types;decl%kinds=cb%kinds;decl%intents=cb%intents;decl%kind_symbols=cb%kind_symbols
                    decl%ranks=cb%ranks;decl%dimensions=cb%dimensions;decl%extent_words=cb%extent_words;decl%lengths=cb%lengths;decl%attributes=cb%attributes
                    if(allocated(cb%callbacks))then
                        allocate(decl%children(size(cb%callbacks)))
                        do j=1,size(cb%callbacks)
                            decl%children(j)=prototype_callback_leaf(cb%callbacks(j))
                        end do
                    end if
                    if(.not.allocated(row%callbacks))allocate(row%callbacks(0))
                    row%callbacks=[row%callbacks,decl]
                    if(peek(p)=='end')exit
                end do
                call expect(p,'end');call expect(p,'interface');call finish_line(p)
                cycle
            end if
            typ=type_name(peek(p))
            if(typ==0.or.is_derived_type(typ))goto 900
            p%p=p%p+1;kindname='';kind_value=4;kind_symbol=0; charlen=-1
            if(typ==ty_derived_base)then
                if(row%dependency<1.or.row%dependency>=m)goto 900
                call expect(p,'(');call read_name(p,name);call expect(p,')')
                type_id=0
                do j=1,p%prog%nt
                    associate(v=>p%prog%derived_types(j))
                    if(v%module_id/=row%dependency.or.v%name/=name.or..not.v%is_public)cycle
                    if(type_id/=0)goto 900
                    type_id=j
                    end associate
                end do
                if(type_id==0)goto 900
                typ=ty_derived_base+type_id
            else if(typ==ty_character)then
                charlen=1
                if(take(p,'('))then
                    if(take(p,'len'))call expect(p,'=')
                    if(take(p,'*'))then
                        charlen=-2
                    else
                        if(p%tokens(p%p)%kind/=tk_integer)goto 900
                        read(p%tokens(p%p)%text,*,iostat=ios)charlen
                        if(ios/=0.or.charlen<0.or.charlen>65536)goto 900
                        p%p=p%p+1
                    end if
                    call expect(p,')')
                end if
            else if(take(p,'('))then
                if(take(p,'kind'))call expect(p,'=')
                if(p%tokens(p%p)%kind==tk_integer.and.(peek(p)=='4'.or.peek(p)=='8'))then
                    kindname=peek(p);p%p=p%p+1
                    if(kindname=='8')kind_value=8
                else if(typ==ty_integer.and.take(p,'selected_int_kind'))then
                    call expect(p,'('); call expect(p,'9'); call expect(p,')')
                    kindname='selected_int_kind(9)'
                else
                    call read_name(p,kindname)
                    if(row%dependency==0)goto 900
                    do j=1,p%prog%ns
                        if(p%prog%symbols(j)%scope/=-row%dependency.or.p%prog%symbols(j)%name/=kindname)cycle
                        if(kind_symbol/=0.or..not.valid_use_parameter_rename(p%prog,row%dependency,j))goto 900
                        if(.not.any(p%prog%symbols(j)%constant_value%i==[4_int64,8_int64]))goto 900
                        kind_symbol=j;kind_value=int(p%prog%symbols(j)%constant_value%i)
                    end do
                    if(kind_symbol==0)goto 900
                end if
                call expect(p,')')
            end if
            intent_code=0; decl_rank=0; decl_dims=0; attrs=0;decl_words=prototype_extent_unused
            do while(take(p,','))
                if(take(p,'dimension'))then
                    if(decl_rank/=0)goto 900
                    call read_module_external_shape(p,row,decl_rank,decl_dims,decl_words)
                    if(p%diag%code/=0)return
                    cycle
                end if
                attr=-1
                if(take(p,'optional'))then
                    attr=prototype_optional
                else if(take(p,'pointer'))then
                    attr=prototype_pointer
                else if(take(p,'target'))then
                    attr=prototype_target
                end if
                if(attr>=0)then
                    if(btest(attrs,attr))goto 900
                    attrs=ibset(attrs,attr)
                    cycle
                end if
                if(.not.take(p,'intent').or.intent_code/=0)goto 900
                call expect(p,'(')
                select case(peek(p))
                case('in');intent_code=1
                case('out');intent_code=2
                case('inout');intent_code=3
                case default;goto 900
                end select
                p%p=p%p+1
                call expect(p,')')
            end do
            call expect(p,'::')
            do while(p%diag%code==0)
                if(peek(p)==result_variable.and.row%is_function)then
                    call read_generic_capable_name(p,name)
                else
                    call read_name(p,name)
                end if
                if(p%diag%code/=0)return
                rank=decl_rank;dims=decl_dims;words=decl_words
                if(peek(p)=='(')then
                    if(rank/=0)goto 900
                    call read_module_external_shape(p,row,rank,dims,words)
                    if(p%diag%code/=0)return
                end if
                do d=1,row%n
                    if(row%names(d)==name)exit
                end do
                if(d>row%n)then
                    if(.not.row%is_function.or.name/=result_variable.or.intent_code/=0.or.charlen==-2)goto 900
                    if(attrs/=0.and.attrs/=ibset(0,prototype_pointer))goto 900
                    if(any(dims==-1).and..not.btest(attrs,prototype_pointer))goto 900
                    d=module_external_result_slot
                end if
                if(row%types(d)/=0.or.module_external_callback_slot(row,d)/=0)goto 900
                row%types(d)=typ;row%kinds(d)=kind_value;row%intents(d)=intent_code;row%ranks(d)=rank
                row%kind_names(d)=kindname;row%kind_symbols(d)=kind_symbol;row%dimensions(:,d)=dims
                row%lengths(d)=charlen;row%attributes(d)=attrs;row%extent_words(:,:,d)=words
                if(.not.take(p,','))exit
            end do
            call finish_line(p)
        end do
        if(p%diag%code/=0)return
        if(row%n<1)goto 900
        do d=1,row%n
            if(module_external_callback_slot(row,d)>0)cycle
            if(row%types(d)==0)goto 900
        end do
        if(row%is_function.and.row%types(module_external_result_slot)==0)goto 900
        call expect(p,'end');call expect(p,trim(category))
        if(p%tokens(p%p)%kind==tk_name)then
            if(peek(p)/=row%name)goto 900
            p%p=p%p+1
        end if
        call finish_line(p)
        if(p%diag%code/=0)return
        return
900     call error(p,'Unsupported external INTERFACE prototype: expected explicit intrinsic formals and bounded shapes')
    end subroutine

    subroutine read_module_external_shape(p,row,rank,dims,words)
        type(parser_t),intent(inout)::p
        type(module_external_interface_t),intent(in)::row
        integer,intent(out)::rank,words(prototype_extent_word_count,3)
        integer(int64),intent(out)::dims(3)
        integer::term_count
        rank=0;dims=0;words=prototype_extent_unused
        call expect(p,'(')
        do while(p%diag%code==0)
            if(rank==3)then
                call error(p,'External INTERFACE prototype supports at most three array dimensions');return
            end if
            rank=rank+1
            if(take(p,':'))then
                dims(rank)=-1
            else
                dims(rank)=prototype_extent_expr
                term_count=0
                call read_prototype_extent(p,row,words(:,rank),term_count,1,1)
                if(p%diag%code/=0)return
            end if
            if(.not.take(p,','))exit
        end do
        call expect(p,')')
    end subroutine

    recursive subroutine read_prototype_extent(p,row,words,n,minimum,depth)
        type(parser_t),intent(inout)::p
        type(module_external_interface_t),intent(in)::row
        integer,intent(inout)::words(:),n
        integer,intent(in)::minimum,depth
        integer::token,ios,slot,dim,op,priority
        character(63)::name
        if(p%diag%code/=0)return
        if(depth>prototype_extent_word_count)goto 900
        if(take(p,'('))then
            call read_prototype_extent(p,row,words,n,1,depth+1)
            call expect(p,')')
        else if(p%tokens(p%p)%kind==tk_integer)then
            read(p%tokens(p%p)%text,*,iostat=ios)token
            if(ios/=0.or.token<0.or.token>max_array_elements)goto 900
            p%p=p%p+1
            call append_prototype_extent_word(p,words,n,token)
        else
            dim=0
            if(take(p,'size'))then
                op=1
                call expect(p,'(');call read_name(p,name)
                if(take(p,','))then
                    if(p%tokens(p%p)%kind/=tk_integer)goto 900
                    read(p%tokens(p%p)%text,*,iostat=ios)dim
                    if(ios/=0.or.dim<1.or.dim>3)goto 900
                    p%p=p%p+1
                end if
                call expect(p,')')
            else
                op=0;call read_name(p,name)
            end if
            if(p%diag%code/=0)return
            do slot=1,row%n
                if(name==row%names(slot))exit
            end do
            if(slot>row%n)goto 900
            if(btest(row%attributes(slot),prototype_optional))goto 900
            if(row%intents(slot)/=1)then
                if(op/=1.or..not.row%is_function.or.row%intents(slot)/=3.or. &
                   row%types(slot)/=ty_real.or.row%ranks(slot)/=1.or.row%attributes(slot)/=0)goto 900
            end if
            if(op==0)then
                if(row%ranks(slot)/=0.or.row%types(slot)/=ty_integer)goto 900
                token=-slot
            else
                if(row%ranks(slot)<1.or.dim>row%ranks(slot))goto 900
                token=-(prototype_size_base+4*(slot-1)+dim)
            end if
            call append_prototype_extent_word(p,words,n,token)
        end if
        do while(p%diag%code==0)
            if(p%tokens(p%p)%kind/=tk_op)exit
            select case(peek(p))
            case('+');op=prototype_extent_add;priority=1
            case('-');op=prototype_extent_sub;priority=1
            case('*');op=prototype_extent_mul;priority=2
            case('/');op=prototype_extent_div;priority=2
            case default;exit
            end select
            if(priority<minimum)exit
            p%p=p%p+1
            call read_prototype_extent(p,row,words,n,priority+1,depth+1)
            if(p%diag%code/=0)return
            call append_prototype_extent_word(p,words,n,op)
        end do
        return
900     call error(p,'Unsupported external INTERFACE extent: use integer literals, required formals, SIZE and arithmetic')
    end subroutine

    subroutine append_prototype_extent_word(p,words,n,word)
        type(parser_t),intent(inout)::p
        integer,intent(inout)::words(:),n
        integer,intent(in)::word
        if(n>=size(words))then
            call error(p,'External INTERFACE extent expression is too complex');return
        end if
        n=n+1;words(n)=word
    end subroutine

    logical function named_external_prototype_block(p) result(ok)
        type(parser_t),intent(in)::p
        integer::t
        ok=.false.
        if(p%p+2>p%n)return
        if(p%tokens(p%p+1)%kind/=tk_name.or.p%tokens(p%p+2)%kind/=tk_eol)return
        t=p%p+3
        do while(t<=p%n)
            if(p%tokens(t)%kind/=tk_eol)exit
            t=t+1
        end do
        if(t>p%n)return
        if(p%tokens(t)%text=='recursive')t=t+1
        if(t>p%n)return
        ok=p%tokens(t)%text=='subroutine'.or.p%tokens(t)%text=='function'
    end function

    subroutine resolve_module_external_interfaces(p)
        type(parser_t),intent(inout)::p
        integer::j,m,f,k,g,n,rows(max_named_generic_specifics),targets(max_named_generic_specifics)
        type(generic_t)::candidate
        type(generic_t),allocatable::grown(:)
        integer::ios
        if(.not.allocated(p%prog%module_external_interfaces))return
        do j=1,size(p%prog%module_external_interfaces)
            associate(a=>p%prog%module_external_interfaces(j))
            m=a%owner
            if(p%prog%module_private(m).or.any(p%private_names(:,m)==a%name).or. &
               any(p%public_names(:,m)==a%name))then
                call error(p,'Unnamed module INTERFACE requires default PUBLIC accessibility');return
            end if
            do f=1,p%prog%np
                if(.not.standalone_external_procedure(p%prog%procedures(f)))cycle
                if(p%prog%procedures(f)%name/=a%name)cycle
                if(a%group==''.and.module_external_bindable(a))then
                    if(vector_external_inout_profile(p%prog,f))then
                        if(a%n==size(p%prog%procedures(f)%args))then
                            if(any(a%intents(:a%n)/=p%prog%symbols(p%prog%procedures(f)%args)%dummy_intent))then
                                call fail(p%diag,'External INTERFACE INTENT differs from definition for '//trim(a%name),a%line,a%column)
                                return
                            end if
                        end if
                    end if
                    a%target=f
                end if
            end do
            end associate
        end do
        do j=1,size(p%prog%module_external_interfaces)
            associate(head=>p%prog%module_external_interfaces(j))
            m=head%owner
            if(head%group==''.or.module_external_generic_slot(p%prog,m,head%group)/=j)cycle
            if(any(p%private_names(:,m)==head%group).or.any(p%public_names(:,m)==head%group))cycle
            if(reserved(trim(head%group)))cycle
            n=0;rows=0;targets=0
            do k=j,size(p%prog%module_external_interfaces)
                associate(a=>p%prog%module_external_interfaces(k))
                if(a%owner/=m.or.a%group/=head%group)cycle
                if(n==size(rows).or..not.external_generic_profile(a))exit
                do f=1,p%prog%np
                    if(.not.standalone_external_procedure(p%prog%procedures(f)))cycle
                    if(p%prog%procedures(f)%name==a%name)exit
                end do
                if(f>p%prog%np)exit
                n=n+1;rows(n)=k;targets(n)=f
                end associate
            end do
            if(k<=size(p%prog%module_external_interfaces).or.n==0.or.p%prog%ng==max_generics)cycle
            g=p%prog%ng+1
            if(g>size(p%prog%generics))then
                allocate(grown(min(max_generics,2*size(p%prog%generics))),stat=ios)
                if(ios/=0)then
                    call error(p,'Unable to allocate external named generic');return
                end if
                grown(:p%prog%ng)=p%prog%generics(:p%prog%ng)
                call move_alloc(grown,p%prog%generics)
            end if
            candidate=generic_t(name=head%group,module_id=m,line=head%line,column=head%column,nprocedures=n,external_group=j)
            candidate%procedures(:n)=targets(:n)
            do k=1,n
                candidate%procedure_names(k)=p%prog%module_external_interfaces(rows(k))%name
                p%prog%module_external_interfaces(rows(k))%target=targets(k)
            end do
            p%prog%ng=g;p%prog%generics(g)=candidate
            if(.not.valid_external_generic(p%prog,g))then
                p%prog%ng=g-1
                p%prog%generics(g)=generic_t()
                p%prog%module_external_interfaces(rows(:n))%target=0
            end if
            end associate
        end do
        if(.not.valid_module_external_interfaces(p%prog,j))then
            if(j>=1.and.j<=size(p%prog%module_external_interfaces))then
                associate(row=>p%prog%module_external_interfaces(j))
                call fail(p%diag,'Inconsistent module INTERFACE for '//trim(row%name),row%line,row%column)
                end associate
            else
                call error(p,'Inconsistent module INTERFACE declarations')
            end if
        end if
    end subroutine

    logical function ode_interface_head(p,head) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::head
        integer::j,n
        ok=.false.;n=0
        if(head<1.or.head>p%n)return
        if(p%tokens(head)%text/='subroutine')return
        do j=head+1,p%n
            if(p%tokens(j)%kind==tk_eol) return
            if(p%tokens(j)%text==',')n=n+1
            if(p%tokens(j)%text==')')exit
        end do
        ok=n==2
    end function

    subroutine declare_blank_common(p,formals)
        type(parser_t),intent(inout)::p
        character(63),intent(in),optional::formals(:)
        character(63)::name
        integer::s,line,col
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call expect(p,'common')
        if(.not.take(p,'//'))then
            if(take(p,'/'))call expect(p,'/')
        end if
        call read_name(p,name)
        if(p%diag%code/=0)return
        if(p%tokens(p%p)%kind/=tk_eol)goto 900
        if(present(formals))then
            if(any(formals==name))goto 900
        end if
        s=find_symbol(p,trim(name))
        if(.not.blank_common_member(p%prog,s))goto 900
        if(p%prog%symbols(s)%scope/=p%scope.or.any(p%prog%symbols(:p%prog%ns)%scope==p%scope.and. &
           p%prog%symbols(:p%prog%ns)%blank_common_line/=0))goto 900
        p%prog%symbols(s)%blank_common_line=line;p%prog%symbols(s)%blank_common_column=col
        call finish_line(p)
        return
900     call fail(p%diag,'Blank COMMON requires one previously declared local scalar INTEGER in each supported program unit',line,col)
    end subroutine

    subroutine declare_main_external_interface(p)
        type(parser_t),intent(inout)::p
        type(main_external_interface_t)::row
        type(module_external_interface_t)::signature
        integer::next,line,col
        type(private_abstract_signature_t)::raw
        type(scalar_callback_signature_t)::sig
        logical::found
        if(p%scope/=0.or.p%lexical_block/=0.or.len_trim(p%prog%name)==0)then
            call error(p,'Standalone explicit INTERFACE requires the named MAIN with IMPLICIT NONE');return
        end if
        next=p%p+1
        do while(next<=p%n)
            if(p%tokens(next)%kind/=tk_eol)exit
            next=next+1
        end do
        if(ode_interface_head(p,next))then
            line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
            call expect(p,'interface');call finish_line(p)
            signature=module_external_interface_t(owner=virtual_interface_owner,line=line,column=col)
            call read_module_external_signature(p,virtual_interface_owner,signature,1)
            if(p%diag%code/=0)return
            if(.not.ode_callback_prototype(signature))then
                call error(p,'Derivative INTERFACE requires REAL scalar IN, REAL(:) IN, and REAL(:) OUT of the same kind');return
            end if
            row=main_external_interface_t(name=signature%name,kind=signature%kinds(1),line=line,column=col)
            row%rank1_signature=signature
            call expect(p,'end');call expect(p,'interface');call finish_line(p)
            if(p%diag%code/=0)return
            call add_interface()
            return
        end if
        if(next<=p%n)then
            if(p%tokens(next)%text=='function')then
                line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
                call expect(p,'interface');call finish_line(p)
                do while(peek(p)=='function'.and.p%diag%code==0)
                    signature=module_external_interface_t(owner=virtual_interface_owner,line=line,column=col)
                    call read_module_external_signature(p,virtual_interface_owner,signature,1,allow_secondary=.true.)
                    if(p%diag%code/=0)return
                    ! This explicitly declared ABI never uses MAIN's
                    ! implicit map; the function and data formal must both
                    ! be explicitly typed in the interface itself.
                    if(p%main_default_implicit.and..not.rank1_real_function_callback_prototype(signature))then
                        call error(p,'Implicit MAIN supports only a fully declared rank-one REAL FUNCTION interface');return
                    end if
                    if(.not.rank1_real_function_callback_prototype(signature).and. &
                       .not.weighted_real_function_callback_prototype(signature).and. &
                       .not.main_scalar_interface_prototype(signature))then
                        call error(p,'Explicit FUNCTION INTERFACE has unsupported argument or result types');return
                    end if
                    row=main_external_interface_t(name=signature%name,kind=signature%kinds(module_external_result_slot), &
                                                  line=line,column=col)
                    row%rank1_signature=signature
                    call add_interface()
                end do
                if(p%diag%code/=0)return
                call expect(p,'end');call expect(p,'interface');call finish_line(p)
                return
            end if
        end if
        if(p%main_default_implicit)then
            call error(p,'Standalone explicit INTERFACE requires the named MAIN with IMPLICIT NONE');return
        end if
        if(.not.allocated(row%rank1_signature))then
            call private_abstract_signature(p,raw,inline=.true.)
            if(p%diag%code/=0)return
            call scalar_callback_signature(raw,0,0,sig,found)
            if(.not.found)then
                call error(p,'Standalone explicit INTERFACE requires REAL(:) IN and same-kind scalar REAL OUT');return
            end if
            row=main_external_interface_t(name=sig%name,kind=sig%kinds(1),line=sig%line,column=sig%column)
        end if
        call add_interface()
    contains
        subroutine add_interface()
        if(main_external_interface_name(p%prog,row%name)/=0)then
            call error(p,'Duplicate standalone explicit INTERFACE declaration');return
        end if
        if(.not.allocated(p%prog%main_external_interfaces))allocate(p%prog%main_external_interfaces(0))
        if(size(p%prog%main_external_interfaces)>=max_main_external_interfaces)then
            call error(p,'Too many standalone explicit INTERFACE declarations');return
        end if
        p%prog%main_external_interfaces=[p%prog%main_external_interfaces,row]
        end subroutine
    end subroutine

    subroutine resolve_main_external_interfaces(p)
        type(parser_t),intent(inout)::p
        integer::j,k,f
        character(63)::name
        if(.not.allocated(p%prog%main_external_interfaces))return
        p%scope=0
        do j=1,size(p%prog%main_external_interfaces)
            name=p%prog%main_external_interfaces(j)%name
            k=find_symbol(p,name)
            if(k/=0.or.p%diag%code/=0)then
                call error(p,'Standalone explicit INTERFACE conflicts with a scoped object');return
            end if
            k=find_generic(p,name)
            if(k/=0.or.p%diag%code/=0)then
                call error(p,'Standalone explicit INTERFACE conflicts with a scoped generic');return
            end if
            k=find_procedure(p,name,allow_public_export=.true.)
            if(k/=0.or.p%diag%code/=0)then
                call error(p,'Standalone explicit INTERFACE conflicts with a scoped procedure');return
            end if
            f=find_procedure(p,name,allow_external=.true.)
            if(f==0.or.p%diag%code/=0)then
                call error(p,'Standalone explicit INTERFACE requires a bundled top-level SUBROUTINE');return
            end if
            p%prog%main_external_interfaces(j)%procedure=f
        end do
        if(.not.valid_main_external_interfaces(p%prog)) &
            call error(p,'Standalone explicit INTERFACE and bundled REAL vector signature do not match')
    end subroutine

    subroutine resolve_typed_external_functions(p)
        type(parser_t),intent(inout)::p
        integer::j,k,f
        character(63)::name
        if(.not.allocated(p%prog%typed_external_functions))return
        p%scope=0
        do j=1,size(p%prog%typed_external_functions)
            name=p%prog%typed_external_functions(j)%name
            if(find_symbol(p,name)/=0.or.p%diag%code/=0)then
                call error(p,'Typed EXTERNAL function conflicts with a scoped declaration');return
            end if
            k=find_generic(p,name)
            if(k/=0.or.p%diag%code/=0)then
                call error(p,'Typed EXTERNAL function conflicts with a scoped generic');return
            end if
            k=find_procedure(p,name,allow_public_export=.true.)
            if(k/=0.or.p%diag%code/=0)then
                call error(p,'Typed EXTERNAL function conflicts with a scoped procedure');return
            end if
            f=find_procedure(p,name,allow_external=.true.)
            if(f==0.or.p%diag%code/=0)then
                call error(p,'Typed EXTERNAL function requires a bundled top-level definition');return
            end if
            p%prog%typed_external_functions(j)%procedure=f
        end do
        if(.not.valid_typed_external_functions(p%prog,require_effects=.false.)) &
            call error(p,'Typed EXTERNAL function declaration and bundled scalar result do not match')
    end subroutine

    logical function procedure_start(p)
        type(parser_t),intent(in)::p
        procedure_start=peek(p)=='function'.or.peek(p)=='subroutine'.or.peek(p)=='pure'.or. &
            peek(p)=='simple'.or.peek(p)=='recursive'.or.peek(p)=='elemental'.or.peek(p)=='impure'.or.type_name(peek(p))/=0
    end function
    subroutine module_specification(p)
        type(parser_t),intent(inout)::p
        integer::m,j,typ,n,k,save_mode,origin,ios
        integer::module_first,abstract_count,first,last,q,a,kind_num,abstract_ranges(2,max_private_abstract_signatures)
        type(scalar_callback_signature_t)::cbsig
        logical::cbsig_found
        character(63)::abstract_names(max_private_abstract_signatures)
        type(private_abstract_signature_t)::abstract
        character(63)::name
        character(12)::limit_text
        logical::pub,found,named_access
        if(p%prog%nm==max_modules) then
            write(limit_text,'(i0)')max_modules
            call error(p,'Module limit exceeded ('//trim(limit_text)//')'); return
        end if
        module_first=p%p;abstract_count=0
        call expect(p,'module'); call read_name(p,name)
        if(p%diag%code/=0) return
        if(any(p%prog%modules==name)) then
            call error(p,'Duplicate module name'); return
        end if
        p%prog%nm=p%prog%nm+1; m=p%prog%nm; p%prog%modules(m)=name; p%scope=-m
        save_mode=0
        call finish_line(p)
        do while(peek(p)=='use'.and.p%diag%code==0)
            call use_statement(p)
        end do
        if(take(p,'implicit')) then
            p%prog%module_implicit_none(m)=.true.
            call expect(p,'none'); call finish_line(p)
        end if
        do while(p%diag%code==0)
            typ=type_name(peek(p))
            if(peek(p)=='type'.and.p%tokens(p%p+1)%text/='(') then
                call derived_definition(p,m)
            else if(peek(p)=='abstract'.and.p%tokens(p%p+1)%text=='interface') then
                if(.not.p%prog%module_private(m).or.p%abstract_signature_count==max_private_abstract_signatures)then
                    call error(p,'ABSTRACT INTERFACE requires prior module PRIVATE and bounded signatures');return
                end if
                first=p%p
                call private_abstract_signature(p,abstract)
                if(p%diag%code/=0)return
                kind_num=0
                if(len_trim(abstract%imported_kind)>0)then
                    a=find_symbol(p,trim(abstract%imported_kind))
                    if(a==0)then
                        call error(p,'ABSTRACT INTERFACE IMPORT requires a visible INTEGER kind PARAMETER');return
                    end if
                    associate(v=>p%prog%symbols(a))
                        if(.not.v%is_parameter.or..not.v%parameter_ready.or.v%typ/=ty_integer.or.v%rank/=0.or.v%constant_value%tag/=ty_integer.or. &
                           (v%constant_value%i/=4_int64.and.v%constant_value%i/=8_int64))then
                            call error(p,'ABSTRACT INTERFACE IMPORT requires a visible INTEGER kind PARAMETER');return
                        end if
                        kind_num=int(v%constant_value%i)
                        do q=1,abstract%n
                            if(abstract%kinds(q)/=abstract%imported_kind)cycle
                            if(abstract%typ(q)==ty_logical.and.v%constant_value%i/=4_int64)then
                                call error(p,'ABSTRACT INTERFACE LOGICAL kind must be 4');return
                            end if
                        end do
                    end associate
                end if
                call scalar_callback_signature(abstract,m,kind_num,cbsig,cbsig_found)
                if(cbsig_found)then
                    if(.not.allocated(p%prog%callback_signatures))allocate(p%prog%callback_signatures(0))
                    p%prog%callback_signatures=[p%prog%callback_signatures,cbsig]
                end if
                abstract_count=abstract_count+1;p%abstract_signature_count=p%abstract_signature_count+1
                abstract_names(abstract_count)=abstract%name
                abstract_ranges(:,abstract_count)=[first,p%p-1]
            else if(peek(p)=='interface') then
                if(p%tokens(p%p+1)%text=='operator') then
                    call operator_interface(p,m)
                else if(p%tokens(p%p+1)%kind==tk_eol)then
                    call declare_module_external_interface(p,m)
                else if(named_external_prototype_block(p))then
                    call declare_module_external_interface(p,m,named=.true.)
                else
                    call generic_interface(p,m)
                end if
            else if(typ/=0) then
                call declaration(p,typ,save_mode)
            else if(take(p,'save')) then
                if(p%tokens(p%p)%kind/=tk_eol)then
                    call error(p,'Only bare SAVE is supported in module specifications');return
                end if
                if(save_mode==1)then
                    call error(p,'Repeated bare module SAVE');return
                else if(save_mode==2)then
                    call error(p,'Bare module SAVE cannot be combined with explicit SAVE attributes');return
                end if
                ! Module data already has persistent storage. No SAVE-local
                ! flag or executable instruction is created for this statement.
                save_mode=1
                call finish_line(p)
            else if(peek(p)=='private'.or.peek(p)=='public') then
                pub=take(p,'public')
                if(.not.pub) call expect(p,'private')
                ! Only a keyword followed by end-of-statement sets the
                ! module default. The delimiter on a named list is optional.
                named_access=take(p,'::')
                if(named_access.or.p%tokens(p%p)%kind/=tk_eol) then
                    do while(p%diag%code==0)
                        call access_name(p,name)
                        if(pub) then
                            n=p%n_public(m)+1; p%n_public(m)=n
                            if(n>max_access_names) then
                                call error(p,'Accessibility name limit exceeded'); return
                            end if
                            p%public_names(n,m)=name
                        else
                            n=p%n_private(m)+1; p%n_private(m)=n
                            if(n>max_access_names) then
                                call error(p,'Accessibility name limit exceeded'); return
                            end if
                            p%private_names(n,m)=name
                        end if
                        if(.not.take(p,',')) exit
                    end do
                else
                    if(p%default_access_set(m)) call error(p,'Default module accessibility specified more than once')
                    p%default_access_set(m)=.true.
                    p%prog%module_private(m)=.not.pub
                end if
                call finish_line(p)
            else
                exit
            end if
        end do
        if(take(p,'contains')) then
            call finish_line(p)
            do while(p%diag%code==0.and.procedure_start(p))
                call procedure_specification(p,m)
            end do
        end if
        if(p%diag%code/=0) return
        ! These private signature names are not callable/importable entities in
        ! the subset. Catch collisions and every unsupported in-module use,
        ! including intrinsic spellings, rather than permitting a fallback.
        last=p%p
        do n=1,abstract_count
            do q=module_first,last-1
                if(q>=abstract_ranges(1,n).and.q<=abstract_ranges(2,n))cycle
                if(p%tokens(q)%kind/=tk_name)cycle
                if(p%tokens(q)%text/=abstract_names(n))cycle
                if(q>=module_first+2.and.q<last-1)then
                    if(p%tokens(q-2)%text=='procedure'.and.p%tokens(q-1)%text=='('.and.p%tokens(q+1)%text==')')cycle
                end if
                p%p=q
                call error(p,'Private ABSTRACT INTERFACE name may not be used as a procedure or other entity');return
            end do
        end do
        call resolve_bindings(p,m)
        if(p%diag%code/=0) return
        call resolve_operators(p,m)
        call resolve_generics(p,m)
        call bind_forward_compound_bounds(p,m)
        if(p%diag%code/=0)return
        do k=1,p%n_public(m)+p%n_private(m)
            if(k<=p%n_public(m)) then
                name=p%public_names(k,m)
            else
                name=p%private_names(k-p%n_public(m),m)
            end if
            if(count(p%public_names(:,m)==name)+count(p%private_names(:,m)==name)>1) &
                call error(p,'Accessibility specified more than once for '//trim(name))
            found=.false.
            do j=1,p%prog%ns
                if(p%prog%symbols(j)%scope==-m.and.p%prog%symbols(j)%name==name) found=.true.
            end do
            do j=1,p%prog%np
                if(p%prog%procedures(j)%module_id==m.and.p%prog%procedures(j)%parent_procedure==0.and. &
                   p%prog%procedures(j)%name==name) found=.true.
            end do
            do j=1,p%prog%nt
                if(p%prog%derived_types(j)%module_id==m.and.p%prog%derived_types(j)%name==name) found=.true.
            end do
            do j=1,p%prog%no
                if(p%prog%operators(j)%module_id==m.and.'operator('//trim(p%prog%operators(j)%op)//')'==name) found=.true.
            end do
            do j=1,p%prog%ng
                if(p%prog%generics(j)%module_id==m.and.p%prog%generics(j)%name==name) found=.true.
            end do
            if(.not.found.and.k<=p%n_public(m))then
                origin=direct_public_parameter_origin(p%prog,m,name)
                if(origin/=0)then
                    if(.not.allocated(p%prog%public_parameter_symbols))then
                        allocate(p%prog%public_parameter_symbols(max_access_names,max_modules),source=0,stat=ios)
                        if(ios/=0)then
                            call error(p,'Unable to allocate public parameter export metadata');return
                        end if
                    end if
                    if(.not.allocated(p%prog%public_parameter_names))then
                        allocate(p%prog%public_parameter_names(max_access_names,max_modules),stat=ios)
                        if(ios/=0)then
                            call error(p,'Unable to allocate public parameter export name metadata');return
                        end if
                        p%prog%public_parameter_names=''
                    end if
                    n=p%prog%n_public_parameter_symbols(m)+1
                    if(n>max_access_names)then
                        call error(p,'Public parameter re-export limit exceeded');return
                    end if
                    p%prog%n_public_parameter_symbols(m)=n
                    p%prog%public_parameter_symbols(n,m)=origin
                    p%prog%public_parameter_names(n,m)=name
                    found=.true.
                end if
            end if
            if(.not.found.and.k<=p%n_public(m))then
                origin=direct_public_procedure_origin(p%prog,m,name)
                if(origin/=0)then
                    if(sum(p%prog%n_public_procedure_targets)>=max_procedures)then
                        call error(p,'Public procedure re-export limit exceeded');return
                    end if
                    if(.not.allocated(p%prog%public_procedure_targets))then
                        allocate(p%prog%public_procedure_targets(max_access_names,max_modules),source=0,stat=ios)
                        if(ios/=0)then
                            call error(p,'Unable to allocate public procedure export metadata');return
                        end if
                    end if
                    n=p%prog%n_public_procedure_targets(m)+1
                    if(n>max_access_names)then
                        call error(p,'Public procedure re-export limit exceeded');return
                    end if
                    p%prog%n_public_procedure_targets(m)=n
                    p%prog%public_procedure_targets(n,m)=origin
                    found=.true.
                end if
            end if
            if(.not.found) call error(p,'Accessibility name has no declaration: '//trim(name))
            if(p%diag%code/=0)return
        end do
        do j=1,p%prog%np
            if(p%prog%procedures(j)%module_id/=m.or.p%prog%procedures(j)%parent_procedure/=0) cycle
            name=p%prog%procedures(j)%name
            p%prog%procedures(j)%is_public=.not.p%prog%module_private(m)
            if(any(p%public_names(:,m)==name)) p%prog%procedures(j)%is_public=.true.
            if(any(p%private_names(:,m)==name)) p%prog%procedures(j)%is_public=.false.
        end do
        do j=1,p%prog%ns
            if(p%prog%symbols(j)%scope/=-m) cycle
            p%prog%symbols(j)%is_public=.not.p%prog%module_private(m)
            if(any(p%public_names(:,m)==p%prog%symbols(j)%name)) p%prog%symbols(j)%is_public=.true.
            if(any(p%private_names(:,m)==p%prog%symbols(j)%name)) p%prog%symbols(j)%is_public=.false.
        end do
        do j=1,p%prog%nt
            if(p%prog%derived_types(j)%module_id/=m) cycle
            name=p%prog%derived_types(j)%name
            if(any(p%public_names(:,m)==name)) p%prog%derived_types(j)%is_public=.true.
            if(any(p%private_names(:,m)==name)) p%prog%derived_types(j)%is_public=.false.
        end do
        do j=1,p%prog%no
            if(p%prog%operators(j)%module_id/=m) cycle
            name='operator('//trim(p%prog%operators(j)%op)//')'
            p%prog%operators(j)%is_public=.not.p%prog%module_private(m)
            if(any(p%public_names(:,m)==name)) p%prog%operators(j)%is_public=.true.
            if(any(p%private_names(:,m)==name)) p%prog%operators(j)%is_public=.false.
        end do
        do j=1,p%prog%ng
            if(p%prog%generics(j)%module_id/=m) cycle
            name=p%prog%generics(j)%name
            p%prog%generics(j)%is_public=.not.p%prog%module_private(m)
            if(any(p%public_names(:,m)==name)) p%prog%generics(j)%is_public=.true.
            if(any(p%private_names(:,m)==name)) p%prog%generics(j)%is_public=.false.
        end do
        call expect(p,'end'); call expect(p,'module')
        if(p%tokens(p%p)%kind==tk_name) then
            if(peek(p)/=trim(p%prog%modules(m))) call error(p,'END MODULE name does not match')
            p%p=p%p+1
        end if
        call finish_line(p); p%scope=0
    end subroutine

    subroutine private_abstract_signature(p,signature,inline)
        type(parser_t),intent(inout)::p
        type(private_abstract_signature_t),intent(out)::signature
        character(63)::name,kind_text
        logical,intent(in),optional::inline
        integer::j,d,typ,direction,decl_line,decl_column,kind_line,kind_column,ios
        logical::assumed
        if(present(inline))signature%inline=inline
        if(.not.signature%inline)call expect(p,'abstract')
        signature%line=p%tokens(p%p)%line;signature%column=p%tokens(p%p)%column
        call expect(p,'interface');call finish_line(p)
        signature%sub_line=p%tokens(p%p)%line;signature%sub_column=p%tokens(p%p)%column
        call expect(p,'subroutine');call read_name(p,signature%name)
        call expect(p,'(')
        if(peek(p)/=')')then
            do while(p%diag%code==0)
                if(signature%n==max_abstract_dummies)then
                    call error(p,'ABSTRACT INTERFACE signature has too many dummy arguments');return
                end if
                call read_name(p,name)
                if(name==signature%name.or.any(signature%names(:signature%n)==name))then
                    call error(p,'Duplicate ABSTRACT INTERFACE signature name');return
                end if
                signature%n=signature%n+1;signature%names(signature%n)=name
                if(.not.take(p,','))exit
            end do
        end if
        call expect(p,')');call finish_line(p)
        if(p%diag%code/=0)return
        if(.not.signature%inline.and.peek(p)=='import')then
            call expect(p,'import');call expect(p,'::');call read_name(p,signature%imported_kind);call finish_line(p)
            if(any(signature%names(:signature%n)==signature%imported_kind).or. &
               signature%name==signature%imported_kind)then
                call error(p,'ABSTRACT INTERFACE IMPORT name conflicts with signature');return
            end if
        end if
        call expect(p,'implicit');call expect(p,'none');call finish_line(p)
        if(signature%inline.and.peek(p)=='integer')then
            signature%inline_kind_line=p%tokens(p%p)%line
            signature%inline_kind_column=p%tokens(p%p)%column
            call expect(p,'integer');call expect(p,',');call expect(p,'parameter');call expect(p,'::')
            call read_name(p,signature%inline_kind_name)
            if(any(signature%names(:signature%n)==signature%inline_kind_name).or. &
               signature%name==signature%inline_kind_name)then
                call error(p,'Inline callback kind PARAMETER must have its own local name');return
            end if
            call expect(p,'=');call expect(p,'selected_real_kind');call expect(p,'(')
            do j=1,2
                if(p%diag%code/=0)return
                if(p%tokens(p%p)%kind/=tk_integer)then
                    call error(p,'Inline callback kind PARAMETER requires two literal SELECTED_REAL_KIND arguments');return
                end if
                read(p%tokens(p%p)%text,*,iostat=ios) signature%inline_pr(j)
                if(ios/=0.or.signature%inline_pr(j)<1.or.signature%inline_pr(j)>10000)then
                    call error(p,'Inline callback kind PARAMETER argument is outside supported bounds');return
                end if
                p%p=p%p+1
                if(j==1)call expect(p,',')
            end do
            call expect(p,')');call finish_line(p)
            signature%inline_kind=selected_real_kind(signature%inline_pr(1),signature%inline_pr(2))
            if(signature%inline_kind/=4.and.signature%inline_kind/=8)then
                call error(p,'Inline callback kind PARAMETER must select REAL kind 4 or 8');return
            end if
        end if
        do j=1,signature%n
            if(p%diag%code/=0)return
            decl_line=p%tokens(p%p)%line;decl_column=p%tokens(p%p)%column
            typ=type_name(peek(p))
            if(p%tokens(p%p)%kind/=tk_name.or.(typ/=ty_integer.and.typ/=ty_real.and.typ/=ty_logical))then
                call error(p,'ABSTRACT INTERFACE requires explicit INTEGER, REAL or LOGICAL dummy declarations');return
            end if
            p%p=p%p+1;kind_text='';kind_line=0;kind_column=0
            if(take(p,'('))then
                if(take(p,'kind'))call expect(p,'=')
                kind_line=p%tokens(p%p)%line;kind_column=p%tokens(p%p)%column
                if(p%tokens(p%p)%kind==tk_integer.and.(peek(p)=='4'.or.peek(p)=='8'))then
                    kind_text=peek(p);p%p=p%p+1
                else
                    call read_name(p,kind_text)
                    if((kind_text/=signature%imported_kind.and.kind_text/=signature%inline_kind_name).or. &
                       len_trim(kind_text)==0)then
                        call error(p,'ABSTRACT INTERFACE kind name must be explicitly imported');return
                    end if
                end if
                if(kind_text=='8'.and.typ==ty_logical)then
                    call error(p,'ABSTRACT INTERFACE LOGICAL kind must be 4');return
                end if
                call expect(p,')')
            end if
            call expect(p,',');call expect(p,'intent');call expect(p,'(')
            if(p%tokens(p%p)%kind/=tk_name)then
                call error(p,'ABSTRACT INTERFACE requires explicit INTENT');return
            end if
            select case(peek(p))
            case('in');direction=1
            case('out');direction=2
            case('inout');direction=3
            case default
                call error(p,'ABSTRACT INTERFACE requires explicit INTENT');return
            end select
            p%p=p%p+1
            call expect(p,')');call expect(p,'::');call read_name(p,name)
            if(p%diag%code/=0)return
            d=0
            do while(d<signature%n)
                d=d+1
                if(signature%names(d)==name)exit
            end do
            if(signature%names(d)/=name.or.signature%typ(d)/=0)then
                call error(p,'Unexpected or duplicate ABSTRACT INTERFACE dummy declaration');return
            end if
            assumed=take(p,'(')
            if(assumed)then
                if(direction/=1.or.typ==ty_logical)then
                    call error(p,'ABSTRACT INTERFACE assumed-size dummy must be INTEGER or REAL INTENT(IN)');return
                end if
                if(take(p,':'))then
                    signature%assumed_shape(d)=.true.
                    assumed=.false.
                else
                    call expect(p,'*')
                end if
                call expect(p,')')
            end if
            signature%typ(d)=typ;signature%direction(d)=direction;signature%kinds(d)=kind_text
            signature%assumed_size(d)=assumed;signature%decl_line(d)=decl_line;signature%decl_column(d)=decl_column
            signature%kind_line(d)=kind_line;signature%kind_column(d)=kind_column
            call finish_line(p)
        end do
        if(any(signature%assumed_shape(:signature%n)).or.signature%inline)then
            if(signature%n/=2.or.any(signature%typ(:2)/=ty_real).or.any(signature%direction(:2)/=[1,2]).or. &
               any(signature%assumed_size(:2)).or.any(signature%assumed_shape(:2).neqv.[.true.,.false.]))then
                call error(p,'Assumed-shape callback signature must be REAL(:) IN and matching scalar REAL OUT');return
            end if
        end if
        call expect(p,'end');call expect(p,'subroutine')
        if(p%tokens(p%p)%kind==tk_name)then
            if(p%diag%code==0.and.peek(p)/=signature%name)call error(p,'ABSTRACT INTERFACE END SUBROUTINE name differs')
            p%p=p%p+1
        end if
        call finish_line(p)
        call expect(p,'end');call expect(p,'interface');call finish_line(p)
    end subroutine

    subroutine scan_private_abstract_signatures(source,signatures,diag,inline_markers)
        character(*),intent(in)::source
        type(private_abstract_signature_t),allocatable,intent(out)::signatures(:)
        type(diagnostic_t),intent(out)::diag
        type(scalar_callback_signature_t),intent(in),optional::inline_markers(:)
        type(parser_t)::p
        type(private_abstract_signature_t)::signature
        integer::j
        logical::inline
        allocate(signatures(0))
        p%token_limit=max_combined_tokens
        call lex(source,p,max_combined_source_bytes)
        if(p%diag%code==0)p%p=1
        do while(p%diag%code==0.and.p%p<p%n)
            if(p%p>1)then
                if(p%tokens(p%p-1)%kind/=tk_eol)then
                    p%p=p%p+1;cycle
                end if
            end if
            inline=.false.
            if(present(inline_markers))then
                if(peek(p)=='interface'.and.p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%kind==tk_eol)then
                    do j=1,size(inline_markers)
                        if(inline_markers(j)%profile/=callback_profile_inline_vector)cycle
                        if(p%tokens(p%p)%line/=inline_markers(j)%line.or.p%tokens(p%p)%column/=inline_markers(j)%column)cycle
                        inline=.true.;exit
                    end do
                end if
            end if
            if(.not.inline.and.(peek(p)/='abstract'.or.p%tokens(p%p)%kind/=tk_name.or.p%tokens(p%p+1)%text/='interface'))then
                p%p=p%p+1;cycle
            end if
            if(size(signatures)==max_private_abstract_signatures)then
                call error(p,'ABSTRACT INTERFACE signature count exceeds limit');exit
            end if
            call private_abstract_signature(p,signature,inline)
            if(p%diag%code/=0)exit
            signatures=[signatures,signature]
        end do
        diag=p%diag
    end subroutine

    subroutine scalar_callback_signature(src,m,import_kind,sig,found)
        type(private_abstract_signature_t),intent(in)::src
        integer,intent(in)::m,import_kind
        type(scalar_callback_signature_t),intent(out)::sig
        logical,intent(out)::found
        integer::i
        found=.false.
        if(src%n<1.or.src%n>max_scalar_callback_args)return
        if(any(src%assumed_shape(:src%n)))then
            if(src%n/=2)return
            if(any(src%typ(:2)/=ty_real).or.any(src%direction(:2)/=[1,2]).or. &
               any(src%assumed_size(:2)).or.any(src%assumed_shape(:2).neqv.[.true.,.false.]))return
            sig%profile=callback_profile_vector
            if(src%inline)sig%profile=callback_profile_inline_vector
        else if(all(src%typ(:src%n)==ty_real).and..not.any(src%assumed_size(:src%n)).and. &
           all(src%direction(:src%n)==1.or.src%direction(:src%n)==2))then
            sig%profile=0
        else if(src%n==3.and.all(src%typ(:3)==[ty_integer,ty_real,ty_real]).and. &
                all(src%assumed_size(:3).eqv.[.false.,.true.,.false.]).and.all(src%direction(:3)==[1,1,2]))then
            sig%profile=callback_profile_newuoa
        else
            return
        end if
        sig%name=src%name;sig%module_id=m;sig%line=src%line;sig%column=src%column;sig%n=src%n
        do i=1,src%n
            select case(src%kinds(i))
            case('','4')
                sig%kinds(i)=4
            case('8')
                sig%kinds(i)=8
            case default
                if(src%inline)then
                    if((src%inline_kind/=4.and.src%inline_kind/=8).or.src%kinds(i)/=src%inline_kind_name)return
                    sig%kinds(i)=src%inline_kind
                else
                    if((import_kind/=4.and.import_kind/=8).or.src%kinds(i)/=src%imported_kind)return
                    sig%kinds(i)=import_kind
                end if
            end select
            sig%intents(i)=src%direction(i)
        end do
        if(callback_uses_assumed_shape(sig%profile))then
            if(sig%kinds(1)/=sig%kinds(2))return
        else if(sig%profile==callback_profile_newuoa)then
            if(sig%kinds(1)/=4.or.sig%kinds(2)/=sig%kinds(3))return
        end if
        if(src%inline.and.sig%profile/=callback_profile_inline_vector)return
        found=.true.
    end subroutine

    subroutine inline_callback_dummy(p,f,m,arg_names,formal_tokens)
        type(parser_t),intent(inout)::p
        integer,intent(in)::f,m,formal_tokens(:)
        character(63),intent(in)::arg_names(:)
        type(private_abstract_signature_t)::raw
        type(scalar_callback_signature_t)::sig
        type(module_external_interface_t)::proto
        integer::line,col,owner,head,profiles
        logical::found,module_direct
        head=p%p+1
        do while(head<=p%n)
            if(p%tokens(head)%kind/=tk_eol)exit
            head=head+1
        end do
        if(m==0.and.ode_interface_head(p,head))then
            if(head+1>=p%n)goto 900
            if(.not.any(arg_names==p%tokens(head+1)%text))then
                if(.not.valid_legacy_callback_caller(p%prog,f).and..not.rank1_callback_function_owner(p%prog,f))goto 900
                line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
                owner=virtual_interface_owner
                call expect(p,'interface');call finish_line(p)
                do while(peek(p)=='subroutine'.and.p%diag%code==0)
                    proto=module_external_interface_t(owner=owner,line=line,column=col)
                    call read_module_external_signature(p,owner,proto,1)
                    if(p%diag%code/=0)return
                    if(.not.ode_callback_prototype(proto).or.any(arg_names==proto%name))goto 900
                    if(.not.allocated(p%prog%scoped_jacobians))allocate(p%prog%scoped_jacobians(0))
                    if(size(p%prog%scoped_jacobians)>=max_scoped_jacobians)goto 900
                    if(scoped_jacobian_name(p%prog,f,proto%name)/=0)goto 900
                    p%prog%scoped_jacobians=[p%prog%scoped_jacobians,scoped_jacobian_t(f,proto)]
                end do
                call expect(p,'end');call expect(p,'interface');call finish_line(p)
                return
            end if
            if(.not.valid_legacy_callback_caller(p%prog,f))goto 900
            if(p%abstract_signature_count>=max_private_abstract_signatures)goto 900
            line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
            owner=virtual_interface_owner
            call expect(p,'interface');call finish_line(p)
            proto=module_external_interface_t(owner=owner,line=line,column=col)
            call read_module_external_signature(p,owner,proto,1)
            if(p%diag%code/=0)return
            if(.not.ode_callback_prototype(proto))goto 900
            sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=3,profile=callback_profile_ode)
            sig%kinds(:3)=proto%kinds(:3);sig%intents(:3)=proto%intents(:3)
            sig%vector_prototype=proto
            call install(sig%name)
            if(p%diag%code/=0)return
            if(peek(p)=='subroutine')then
                if(size(arg_names)<4.or.p%abstract_signature_count>=max_private_abstract_signatures)goto 900
                profiles=sig%kinds(1)
                proto=module_external_interface_t(owner=owner,line=line,column=col)
                call read_module_external_signature(p,owner,proto,1)
                if(p%diag%code/=0)return
                if(jacobian_prototype(proto))then
                    if(sig%name/=arg_names(size(arg_names)).or.any(arg_names==proto%name).or.proto%kinds(1)/=profiles)goto 900
                    if(.not.allocated(p%prog%scoped_jacobians))allocate(p%prog%scoped_jacobians(0))
                    if(size(p%prog%scoped_jacobians)>=max_scoped_jacobians)goto 900
                    if(scoped_jacobian_name(p%prog,f,proto%name)/=0)goto 900
                    p%prog%scoped_jacobians=[p%prog%scoped_jacobians,scoped_jacobian_t(f,proto)]
                    call expect(p,'end');call expect(p,'interface');call finish_line(p)
                    return
                end if
                if(sig%name/=arg_names(size(arg_names)-1))goto 900
                if(.not.ode_stepper_prototype(proto).or.proto%kinds(1)/=profiles)goto 900
                if(proto%name/=arg_names(size(arg_names)))goto 900
                sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=8,profile=callback_profile_ode_stepper)
                sig%kinds=proto%kinds(:8);sig%intents=proto%intents(:8)
                sig%vector_prototype=proto
                call install(sig%name)
                if(p%diag%code/=0)return
            end if
            call expect(p,'end');call expect(p,'interface');call finish_line(p)
            return
        end if
        if(head<=p%n)then
            module_direct=.false.
            if(m>0.and.head<p%n.and.p%tokens(head)%text=='function')then
                associate(q=>p%prog%procedures(f))
                module_direct=.not.q%is_subroutine.and.q%parent_procedure==0.and..not.q%is_pure.and. &
                    .not.q%is_simple.and..not.q%is_elemental.and..not.q%is_recursive.and..not.q%has_impure_prefix.and. &
                    .not.any(arg_names==p%tokens(head+1)%text)
                end associate
            end if
            if((m==0.or.module_direct).and.p%tokens(head)%text=='function')then
                if(.not.module_direct.and..not.valid_legacy_callback_caller(p%prog,f).and. &
                   .not.rank1_callback_function_owner(p%prog,f))goto 900
                if(p%abstract_signature_count>=max_private_abstract_signatures)goto 900
                line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
                owner=virtual_interface_owner
                call expect(p,'interface');call finish_line(p)
                profiles=0
                do while(peek(p)=='function'.and.p%diag%code==0)
                    if(p%abstract_signature_count>=max_private_abstract_signatures)goto 900
                    proto=module_external_interface_t(owner=owner,line=line,column=col)
                    call read_module_external_signature(p,owner,proto,1)
                    if(p%diag%code/=0)return
                    if(rank1_real_function_callback_prototype(proto).and..not.any(arg_names==proto%name))then
                        if(profiles/=0.or.(.not.module_direct.and..not.valid_legacy_callback_caller(p%prog,f)).or.peek(p)/='end')goto 900
                        if(.not.allocated(p%prog%scoped_vector_interfaces))allocate(p%prog%scoped_vector_interfaces(0))
                        if(size(p%prog%scoped_vector_interfaces)>=max_scoped_vector_interfaces)goto 900
                        if(scoped_vector_interface_name(p%prog,f,proto%name)/=0)goto 900
                        p%prog%scoped_vector_interfaces=[p%prog%scoped_vector_interfaces,scoped_vector_interface_t(f,proto)]
                        call expect(p,'end');call expect(p,'interface');call finish_line(p)
                        return
                    end if
                    if(module_direct)goto 900
                    if(rank1_real_function_callback_prototype(proto))then
                        sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=1,profile=callback_profile_rank1_function)
                    else if(real_scalar_function_callback_prototype(proto))then
                        if(.not.rank1_callback_function_owner(p%prog,f).and..not.valid_legacy_callback_caller(p%prog,f))goto 900
                        sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=1,profile=callback_profile_real_scalar_function)
                    else if(weighted_real_function_callback_prototype(proto))then
                        if(.not.valid_legacy_callback_caller(p%prog,f))goto 900
                        sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=proto%n,profile=callback_profile_weighted_function)
                    else
                        call fail(p%diag,'Inline FUNCTION requires one read-only REAL(:) for vector callbacks, '// &
                            'or one read-only scalar REAL for a same-kind scalar callback',line,col)
                        return
                    end if
                    if(profiles>0.and.(profiles/=callback_profile_real_scalar_function.or.profiles/=sig%profile))goto 900
                    profiles=sig%profile
                    sig%kinds(:sig%n)=proto%kinds(:sig%n);sig%intents(:sig%n)=1
                    sig%vector_prototype=proto
                    call install(sig%name)
                    if(p%diag%code/=0)return
                end do
                if(peek(p)=='subroutine'.and.profiles==callback_profile_rank1_function.and..not.module_direct)then
                    if(size(arg_names)/=4.or.sig%name/=arg_names(1))goto 900
                    if(.not.rank1_callback_function_owner(p%prog,f))goto 900
                    profiles=sig%kinds(1)
                    proto=module_external_interface_t(owner=owner,line=line,column=col)
                    call read_module_external_signature(p,owner,proto,1)
                    if(p%diag%code/=0)return
                    if(.not.quad_stepper_prototype(proto).or.proto%kinds(2)/=profiles.or.proto%name/=arg_names(4))goto 900
                    sig=scalar_callback_signature_t(name=proto%name,line=line,column=col,n=5,profile=callback_profile_quad_stepper)
                    sig%kinds(:5)=proto%kinds(:5);sig%intents(:5)=proto%intents(:5)
                    sig%vector_prototype=proto
                    call install(sig%name)
                    if(p%diag%code/=0)return
                end if
                call expect(p,'end');call expect(p,'interface');call finish_line(p)
                return
            end if
        end if
        if(.not.callback_caller_allowed(p%prog,f).or.m<1.or.m>p%prog%nm)goto 900
        if(.not.p%prog%module_private(m).or.p%abstract_signature_count>=max_private_abstract_signatures)goto 900
        call private_abstract_signature(p,raw,inline=.true.)
        if(p%diag%code/=0)return
        call scalar_callback_signature(raw,m,0,sig,found)
        if(.not.found)goto 900
        call install(raw%name)
        return
900     call error(p,'Inline callback INTERFACE has unsupported dummy count, input or result')
    contains
        subroutine install(nm)
            character(*),intent(in)::nm
            integer::s,k,j,i,nobj
            nobj=0
            if(.not.any(arg_names==nm).or.p%prog%ns>=max_symbols)goto 900
            do j=1,p%prog%ns
                if(p%prog%symbols(j)%scope/=f)cycle
                if(p%prog%symbols(j)%name==nm)goto 900
                if(p%prog%symbols(j)%typ/=ty_callback)cycle
                k=p%prog%symbols(j)%callback_signature
                if(k<1.or.k>size(p%prog%callback_signatures))goto 900
                if(sig%profile==callback_profile_ode_stepper)then
                    if(nobj/=0.or.p%prog%callback_signatures(k)%profile/=callback_profile_ode)goto 900
                    if(p%prog%callback_signatures(k)%line/=sig%line.or.p%prog%callback_signatures(k)%column/=sig%column)goto 900
                else if(sig%profile==callback_profile_quad_stepper)then
                    if(nobj/=0.or.p%prog%callback_signatures(k)%profile/=callback_profile_rank1_function)goto 900
                    if(p%prog%callback_signatures(k)%line/=sig%line.or.p%prog%callback_signatures(k)%column/=sig%column)goto 900
                else
                    if(sig%profile/=callback_profile_real_scalar_function.or.p%prog%callback_signatures(k)%profile/=sig%profile)goto 900
                end if
                nobj=nobj+1
            end do
            if(nobj>=2)goto 900
            do j=1,size(arg_names)
                if(arg_names(j)==nm)exit
            end do
            i=formal_tokens(j)
            if(.not.allocated(p%prog%callback_signatures))allocate(p%prog%callback_signatures(0))
            k=size(p%prog%callback_signatures)+1
            if(k>max_scalar_callback_signatures)goto 900
            p%prog%callback_signatures=[p%prog%callback_signatures,sig]
            s=p%prog%ns+1;p%prog%ns=s
            p%prog%symbols(s)=symbol_t(name=nm,scope=f,line=p%tokens(i)%line,column=p%tokens(i)%column, &
                                     typ=ty_callback,is_dummy=.true.,dummy_intent=1,callback_signature=k)
            p%abstract_signature_count=p%abstract_signature_count+1
            if(.not.valid_callback_dummy(p%prog,s,require_slot=.false.))goto 900
            return
900         call error(p,'Inline callback must name a distinct supported procedure dummy')
        end subroutine

    end subroutine

    logical function bare_external_start(p) result(ok)
        type(parser_t),intent(in)::p
        ok=peek(p)=='external'
        if(.not.ok)return
        ok=p%tokens(p%p+1)%text==':' .or. p%tokens(p%p+1)%text=='::' .or. &
           p%tokens(p%p+1)%kind==tk_name
    end function

    subroutine declare_legacy_callback_external(p,f,arg_names)
        type(parser_t),intent(inout)::p
        integer,intent(in)::f
        character(63),intent(in),optional::arg_names(:)
        type(scalar_callback_signature_t)::sig
        type(main_external_interface_t)::decl
        character(63)::name
        integer::line,col,j,k
        call expect(p,'external')
        if(take(p,'::'))continue
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call read_name(p,name)
        if(p%diag%code/=0)return
        call finish_line(p)
        if(p%diag%code/=0)return
        if(f==0)then
            if(len_trim(p%prog%name)==0.or.legacy_callback_main_slot(p%prog,name)/=0)goto 900
            if(.not.allocated(p%prog%legacy_callback_externals))allocate(p%prog%legacy_callback_externals(0))
            if(size(p%prog%legacy_callback_externals)>=max_main_external_interfaces)goto 900
            decl=main_external_interface_t(name=name,line=line,column=col)
            p%prog%legacy_callback_externals=[p%prog%legacy_callback_externals,decl]
        else
            if(.not.present(arg_names).or..not.valid_legacy_callback_caller(p%prog,f))goto 900
            if(.not.any(arg_names==name).or.p%prog%ns>=max_symbols)goto 900
            do j=1,p%prog%ns
                if(p%prog%symbols(j)%scope/=f)cycle
                if(p%prog%symbols(j)%name==name.or.p%prog%symbols(j)%typ==ty_callback)goto 900
            end do
            if(.not.allocated(p%prog%callback_signatures))allocate(p%prog%callback_signatures(0))
            k=size(p%prog%callback_signatures)+1
            if(k>max_scalar_callback_signatures)goto 900
            sig=scalar_callback_signature_t(name=name,line=line,column=col,n=3,profile=callback_profile_legacy)
            sig%kinds(:3)=[4,8,8];sig%intents(:3)=[1,1,2]
            p%prog%callback_signatures=[p%prog%callback_signatures,sig]
            j=p%prog%ns+1;p%prog%ns=j
            p%prog%symbols(j)=symbol_t(name=name,scope=f,line=line,column=col,typ=ty_callback, &
                                      is_dummy=.true.,dummy_intent=1,callback_signature=k)
            if(.not.valid_callback_dummy(p%prog,j,require_slot=.false.))goto 900
        end if
        return
900     call fail(p%diag,'Unsupported or conflicting legacy callback EXTERNAL declaration',line,col)
    end subroutine

    subroutine resolve_main_legacy_callback_externals(p)
        type(parser_t),intent(inout)::p
        integer::j,f
        if(.not.allocated(p%prog%legacy_callback_externals))return
        do j=1,size(p%prog%legacy_callback_externals)
            associate(a=>p%prog%legacy_callback_externals(j))
            f=find_procedure(p,a%name,allow_external=.true.)
            if(find_symbol(p,a%name)/=0.or.find_generic(p,a%name)/=0.or. &
               main_external_interface_name(p%prog,a%name)/=0.or.typed_external_function_slot(p%prog,a%name)/=0.or. &
               .not.legacy_callback_target_shape(p%prog,f))then
                call fail(p%diag,'EXTERNAL callback target requires a bundled supported scalar-output or rectangular REAL(8) callback',a%line,a%column)
                return
            end if
            a%procedure=f
            end associate
        end do
    end subroutine

    subroutine callback_dummy_declaration(p,f,m,arg_names)
        type(parser_t),intent(inout)::p
        integer,intent(in)::f,m
        character(63),intent(in)::arg_names(:)
        character(63)::iface,name
        integer::k,j,s,line,col
        if(.not.callback_caller_allowed(p%prog,f))then
            call error(p,'PROCEDURE(interface) callback dummies require an ordinary module SUBROUTINE');return
        end if
        call expect(p,'procedure');call expect(p,'(');call read_name(p,iface);call expect(p,')')
        call expect(p,'::')
        if(p%diag%code/=0)return
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call read_name(p,name)
        if(p%diag%code/=0)return
        if(.not.any(arg_names==name))then
            call error(p,'PROCEDURE(interface) must declare a required callback dummy, not a procedure variable');return
        end if
        if(.not.allocated(p%prog%callback_signatures))then
            call error(p,'PROCEDURE(interface) callback requires a private scalar REAL IN/OUT or exact numeric assumed-size signature');return
        end if
        k=0
        do j=1,size(p%prog%callback_signatures)
            if(p%prog%callback_signatures(j)%name/=iface.or.p%prog%callback_signatures(j)%module_id/=m.or. &
               p%prog%callback_signatures(j)%profile==callback_profile_inline_vector)cycle
            if(k/=0)then
                call error(p,'Ambiguous private callback interface');return
            end if
            k=j
        end do
        if(k==0)then
            call error(p,'PROCEDURE(interface) callback requires a private scalar REAL IN/OUT or exact numeric assumed-size signature');return
        end if
        if(p%prog%ns==max_symbols)then
            call error(p,'Symbol limit exceeded');return
        end if
        do j=1,p%prog%ns
            if(p%prog%symbols(j)%scope/=f)cycle
            if(p%prog%symbols(j)%name==name.or.p%prog%symbols(j)%typ==ty_callback)then
                call error(p,'Duplicate declaration or more than one callback dummy');return
            end if
        end do
        s=p%prog%ns+1;p%prog%ns=s
        p%prog%symbols(s)=symbol_t(name=name,scope=f,line=line,column=col,typ=ty_callback, &
                                 is_dummy=.true.,dummy_intent=1,callback_signature=k)
        if(.not.valid_callback_dummy(p%prog,s,require_slot=.false.))then
            call error(p,'Invalid callback dummy metadata');return
        end if
        call finish_line(p)
    end subroutine

    integer function callback_actual_argument(p,dummy) result(r)
        type(parser_t),intent(inout)::p
        integer,intent(in)::dummy
        character(63)::name
        integer::line,col,s,f,k
        r=0
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call read_name(p,name)
        if(p%diag%code/=0)return
        if(peek(p)/=','.and.peek(p)/=')')then
            call error(p,'Callback actual must be one bare named module or directly contained subroutine, or the current callback dummy');return
        end if
        s=find_symbol(p,trim(name));f=0
        if(s==0)then
            if(find_generic(p,trim(name))/=0)then
                call error(p,'Generic callback targets are not supported');return
            end if
            f=find_procedure(p,trim(name))
            if(f==0.and.p%scope==0.and.p%lexical_block==0)then
                k=main_external_interface_name(p%prog,name)
                if(k>0)f=p%prog%main_external_interfaces(k)%procedure
                if(f==0)then
                    k=legacy_callback_main_slot(p%prog,name)
                    if(k>0)f=p%prog%legacy_callback_externals(k)%procedure
                end if
            end if
        end if
        if(p%diag%code/=0)return
        r=add_expr(p,expr_t(kind=ex_callback_actual,typ=ty_callback,line=line,column=col,symbol=f,left=s))
        if(.not.valid_callback_reference(p%prog,r,dummy,p%scope,p%lexical_block,check_body=.false.)) &
            call error(p,'Callback actual does not match the required visible scalar REAL interface')
    end function

    integer function callback_vector_argument(p,real_kind) result(r)
        type(parser_t),intent(inout)::p
        integer,intent(in)::real_kind
        integer::s,line,col
        integer(int64)::extent
        character(63)::name
        r=0
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call read_name(p,name)
        if(p%diag%code/=0)return
        if(peek(p)/=','.and.peek(p)/=')')then
            call error(p,'Callback array actual must be one bare whole rank-one REAL variable');return
        end if
        s=find_symbol(p,trim(name))
        if(p%diag%code/=0)return
        if(s<=0)then
            call error(p,'Unknown whole callback array: '//trim(name));return
        end if
        associate(v=>p%prog%symbols(s))
        extent=-1_int64
        if(.not.v%is_allocatable.and..not.v%assumed_size)extent=max(0_int64,v%upper_bound-v%lower_bound+1_int64)
        end associate
        r=add_expr(p,expr_t(kind=ex_callback_vector,typ=ty_real,rank=1,real_kind=real_kind, &
                            extent=extent,line=line,column=col,symbol=s))
        if(.not.valid_callback_vector_actual(p%prog,r,p%scope,real_kind)) &
            call error(p,'Callback array requires matching whole private local REAL rank-one storage or required readonly REAL(*)')
    end function

    subroutine invoke_callback_statement(p,ins,s)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer,intent(in)::s
        integer::item(max(max_scalar_callback_args,9)),n,b,k,profile,limit,derivative,map
        character(63)::name
        n=0;k=p%prog%symbols(s)%callback_signature
        profile=p%prog%callback_signatures(k)%profile
        limit=max_scalar_callback_args;derivative=0;map=0
        if(profile==callback_profile_quad_stepper)then
            map=quad_sibling_map(p%prog,s)
            if(map==0)then
                call error(p,'Quadrature stepper requires its current sibling vector function dummy');return
            end if
            limit=5
        end if
        if(profile==callback_profile_ode_stepper)then
            derivative=ode_sibling_derivative(p%prog,s)
            if(derivative==0)then
                call error(p,'Nested stepper requires its current sibling derivative dummy');return
            end if
            limit=9
        end if
        call read_name(p,name);call expect(p,'(')
        if(peek(p)/=')')then
            do while(p%diag%code==0)
                if(n==limit)then
                    call error(p,'Callback invocation has too many actual arguments');return
                end if
                n=n+1
                if(profile==callback_profile_newuoa.and.n==2)then
                    item(n)=callback_vector_argument(p,p%prog%callback_signatures(k)%kinds(2))
                else if(profile==callback_profile_ode_stepper.and.n==9)then
                    item(n)=callback_actual_argument(p,derivative)
                else if(profile==callback_profile_quad_stepper.and.n==1)then
                    item(n)=callback_actual_argument(p,map)
                else
                    item(n)=expression(p,0)
                end if
                if(.not.take(p,','))exit
            end do
        end if
        call expect(p,')')
        if(p%diag%code/=0)return
        if(profile==callback_profile_legacy.and.n==4)then
            do b=1,p%prog%nc
                if(p%prog%code(b)%op/=op_invoke_callback.or.p%prog%code(b)%symbol/=s)cycle
                call error(p,'Inconsistent legacy callback argument counts');return
            end do
            profile=callback_profile_rect
            p%prog%callback_signatures(k)%profile=profile
            p%prog%callback_signatures(k)%n=4
            p%prog%callback_signatures(k)%kinds(:4)=[4,4,8,8]
            p%prog%callback_signatures(k)%intents(:4)=[1,1,1,2]
        end if
        ins%op=op_invoke_callback;ins%symbol=s;ins%items=item(:n);ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(.not.valid_callback_operation(p%prog,ins))then
            if(profile==callback_profile_newuoa)then
                call error(p,'Assumed-size callback CALL requires INTEGER n, whole rank-one REAL x, and writable REAL f')
            else if(profile==callback_profile_ode_stepper)then
                call error(p,'Nested stepper CALL requires eight matching data actuals and its sibling derivative, without writable overlap')
            else if(profile==callback_profile_quad_stepper)then
                call error(p,'Quadrature stepper CALL requires its sibling vector function, two same-kind bounds, a private writable REAL cell, and an INTEGER stage')
            else if(profile==callback_profile_rect)then
                call error(p,'Rectangular callback CALL requires integer m,n, input x(n), and distinct writable work(m)')
            else if(callback_uses_assumed_shape(profile))then
                call error(p,'Assumed-shape callback CALL requires a bare whole readable REAL vector and one writable REAL scalar or local cell')
            else
                call error(p,'Callback CALL requires matching scalar REAL operands and distinct writable OUT actuals')
            end if
            return
        end if
        call finish_line(p);b=emit(p,ins)
    end subroutine

    subroutine implicit_real_procedure_statement(p,f)
        type(parser_t),intent(inout)::p
        integer,intent(in)::f
        integer::source_line,source_column,k,root,t,selector
        if(.not.callback_caller_allowed(p%prog,f).or.f<=0.or.peek(p)/='real')then
            call error(p,'Supported IMPLICIT is NONE or REAL(kind) (A-H,O-Z) in an ordinary module SUBROUTINE');return
        end if
        source_line=p%tokens(p%p-1)%line;source_column=p%tokens(p%p-1)%column
        if(p%p+3>p%n.or.p%tokens(p%p+1)%text/='(')goto 900
        selector=p%p+2
        if(p%tokens(selector)%text=='kind'.and.p%tokens(selector+1)%text=='=')selector=selector+2
        if(selector+1>p%n)goto 900
        select case(p%tokens(selector)%kind)
        case(tk_name)
            if(reserved(p%tokens(selector)%text))goto 900
        case(tk_integer)
            if(p%tokens(selector)%text/='4'.and.p%tokens(selector)%text/='8')goto 900
        case default
            goto 900
        end select
        if(p%tokens(selector+1)%text/=')'.or.p%tokens(selector+1)%kind/=tk_op)goto 900
        t=ty_real
        call type_specification(p,t,k,root)
        if(p%diag%code/=0)return
        if(k/=4.and.k/=8)goto 900
        call expect(p,'(')
        call expect(p,'a');call expect(p,'-');call expect(p,'h');call expect(p,',')
        call expect(p,'o');call expect(p,'-');call expect(p,'z');call expect(p,')')
        call finish_line(p)
        if(p%diag%code/=0)return
        p%prog%procedures(f)%implicit_real_kind=k
        p%prog%procedures(f)%implicit_real_line=source_line
        p%prog%procedures(f)%implicit_real_column=source_column
        p%prog%procedures(f)%implicit_real_kind_expr=root
        return
900     call error(p,'IMPLICIT REAL needs a literal kind 4/8 or a visible named INTEGER kind parameter')
    end subroutine

    subroutine add_implicit_procedure_scalar(p,token,s)
        type(parser_t),intent(inout)::p
        integer,intent(in)::token
        integer,intent(inout)::s
        integer::m,t,k,proc,gen
        character(63)::name
        if(s/=0.or.p%diag%code/=0.or..not.p%procedure_body_implicit_locals.or.p%lexical_block/=0)return
        if(p%scope<=0.or.p%scope>p%prog%np.or.token<1.or.token>=p%n)return
        if(p%prog%procedures(p%scope)%implicit_real_kind==0.or.p%tokens(token)%kind/=tk_name)return
        if(len(p%tokens(token)%text)>63.or.len(p%tokens(token)%text)<1)return
        name=p%tokens(token)%text
        if(reserved(name).or..not.letter(name(1:1)).or.name==p%prog%procedures(p%scope)%name)return
        if(any(p%tokens(token+1)%text==[character(2)::'(','%','=>']))return
        proc=find_procedure(p,trim(name),allow_public_export=.true.)
        if(proc/=0.or.p%diag%code/=0)return
        gen=find_generic(p,trim(name))
        if(gen/=0.or.p%diag%code/=0)return
        if(name(1:1)>='i'.and.name(1:1)<='n')then
            m=p%prog%procedures(p%scope)%module_id
            if(m>0)then
                if(p%prog%module_implicit_none(m))return
            else
                if(.not.default_external_implicit_typing(p%prog%procedures(p%scope)))return
            end if
            t=ty_integer;k=4
        else
            t=ty_real;k=p%prog%procedures(p%scope)%implicit_real_kind
        end if
        if(p%prog%ns>=max_symbols)then
            call error(p,'Symbol limit exceeded');return
        end if
        s=p%prog%ns+1;p%prog%ns=s
        p%prog%symbols(s)=symbol_t(name=name,scope=p%scope,typ=t,real_kind=k,is_public=.false., &
            line=p%tokens(token)%line,column=p%tokens(token)%column,is_implicit_procedure_scalar=.true.)
    end subroutine

    recursive subroutine procedure_specification(p,m,parent,main_host,standalone)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer,intent(in),optional::parent
        logical,intent(in),optional::main_host,standalone
        integer::f,j,k,typ,ns,a,nargs,header_type,header_kind,header_kind_expr,line,col,host
        integer::ndimstat,dimstat(max_procedure_arguments),spec_end,formal_tokens(max_procedure_arguments)
        character(63)::name,result_name,arg_names(max_procedure_arguments)
        character(:),allocatable::unit
        logical::local_none,external
        logical::pure_prefix,simple_prefix,elemental_prefix,impure_prefix,recursive_prefix,sub
        if(p%prog%np==max_procedures) then
            call error(p,'Procedure limit exceeded'); return
        end if
        external=.false.
        if(present(standalone))external=standalone
        host=0
        if(present(parent)) host=parent
        p%scope=-m
        if(host>0) p%scope=host
        line=p%tokens(p%p)%line; col=p%tokens(p%p)%column
        pure_prefix=.false.; simple_prefix=.false.; elemental_prefix=.false.; impure_prefix=.false.; recursive_prefix=.false.
        header_type=0; header_kind=4;header_kind_expr=0
        ! R1529 permits the type and procedure attributes in either order.
        do while(p%diag%code==0)
            select case(peek(p))
            case('recursive')
                if(recursive_prefix) call error(p,'Duplicate RECURSIVE procedure prefix')
                recursive_prefix=.true.; p%p=p%p+1
            case('pure')
                if(pure_prefix) call error(p,'Duplicate PURE procedure prefix')
                pure_prefix=.true.; p%p=p%p+1
            case('impure')
                if(impure_prefix) call error(p,'Duplicate IMPURE procedure prefix')
                impure_prefix=.true.; p%p=p%p+1
            case('elemental')
                if(elemental_prefix) call error(p,'Duplicate ELEMENTAL procedure prefix')
                elemental_prefix=.true.; p%p=p%p+1
            case('simple')
                if(simple_prefix) call error(p,'Duplicate SIMPLE procedure prefix')
                simple_prefix=.true.; p%p=p%p+1
            case default
                if(peek(p)=='class') then
                    call error(p,'CLASS function results are unsupported');return
                end if
                typ=type_name(peek(p))
                if(typ==0) exit
                if(header_type/=0) then
                    call error(p,'Duplicate procedure result type'); return
                end if
                header_type=typ
                call type_specification(p,header_type,header_kind,header_kind_expr)
                if(p%diag%code==0.and.header_kind_expr>0) then
                    if(p%prog%expressions(header_kind_expr)%kind==ex_call) &
                        call error(p,'Typed function headers require a literal or named REAL kind')
                end if
            end select
        end do
        if(p%diag%code/=0) return
        if(impure_prefix.and.(pure_prefix.or.simple_prefix)) then
            call error(p,'IMPURE conflicts with PURE or SIMPLE'); return
        end if
        if(impure_prefix.and..not.elemental_prefix) then
            call error(p,'IMPURE non-ELEMENTAL prefixes are unsupported'); return
        end if
        if(recursive_prefix.and.elemental_prefix) then
            call error(p,'RECURSIVE ELEMENTAL procedures are unsupported'); return
        end if
        col=p%tokens(p%p)%column
        sub=take(p,'subroutine')
        if(sub) then
            unit='subroutine'
            if(header_type/=0) call error(p,'SUBROUTINE cannot have a result type')
        else
            unit='function'; call expect(p,'function')
        end if
        p%prog%np=p%prog%np+1; f=p%prog%np; p%scope=f
        p%prog%procedures(f)%line=line; p%prog%procedures(f)%column=col
        p%prog%procedures(f)%module_id=m
        p%prog%procedures(f)%parent_procedure=host
        if(present(main_host))p%prog%procedures(f)%main_host=main_host
        if(host>0.or.p%prog%procedures(f)%main_host) p%prog%procedures(f)%is_public=.false.
        if(m>0) p%prog%procedures(f)%module_name=p%prog%modules(m)
        if(external)then
            p%prog%procedures(f)%module_name=standalone_external_origin
            p%prog%procedures(f)%is_public=.false.
        end if
        p%prog%procedures(f)%is_subroutine=sub
        p%prog%procedures(f)%is_pure=pure_prefix.or.simple_prefix.or.(elemental_prefix.and..not.impure_prefix)
        p%prog%procedures(f)%is_simple=simple_prefix
        p%prog%procedures(f)%has_pure_prefix=pure_prefix
        p%prog%procedures(f)%has_impure_prefix=impure_prefix
        p%prog%procedures(f)%is_recursive=recursive_prefix
        p%prog%procedures(f)%is_elemental=elemental_prefix
        ! DEALLOCATE is an ordinary Fortran identifier in the distinct
        ! SUBROUTINE and CALL name positions, not the start of a statement.
        if(sub.and.peek(p)=='deallocate')then
            call read_construct_name(p,name)
        else
            call read_name(p,name)
        end if
        p%prog%procedures(f)%name=name
        if(host==0.and.m>0.and.imported_name(p,name)) call error(p,'Module procedure conflicts with USE-associated name')
        if(m>0) then
            if(name==p%prog%modules(m)) call error(p,'Procedure name conflicts with its module')
        end if
        if(external)then
            if(any(p%prog%modules(:p%prog%nm)==name).or.name==p%prog%name.or. &
               any(name==[character(63)::'system','random_number','getcwd','get_command_argument','get_environment_variable', &
                  'date_and_time','system_clock','cpu_time','move_alloc','mvbits','random_init','random_seed']))then
                call error(p,'External subroutine name conflicts with a program unit or reserved intrinsic');return
            end if
        end if
        do j=1,f-1
            if(standalone_external_procedure(p%prog%procedures(j)).neqv.external)cycle
            if(p%prog%procedures(j)%module_id==m.and.p%prog%procedures(j)%parent_procedure==host.and. &
               p%prog%procedures(j)%name==name) &
                call error(p,'Duplicate procedure name')
        end do
        nargs=0; arg_names='';formal_tokens=0
        if((.not.external.and..not.sub).or.peek(p)=='(')then
        call expect(p,'(')
        if(peek(p)/=')') then
            do while(p%diag%code==0)
                if(nargs==max_procedure_arguments) then
                    call error(p,'Procedure argument limit exceeded (128)'); return
                end if
                formal_tokens(nargs+1)=p%p
                if(sub.and.m>0.and.host==0.and.peek(p)=='size')then
                    name='size';p%p=p%p+1
                else
                    call read_name(p,name)
                end if
                if(any(arg_names==name)) call error(p,'Duplicate dummy argument')
                nargs=nargs+1; arg_names(nargs)=name
                if(.not.take(p,',')) exit
            end do
        end if
        call expect(p,')')
        end if
        result_name=''
        if(.not.sub) then
            result_name=p%prog%procedures(f)%name
            if(take(p,'result')) then
                call expect(p,'('); call read_name(p,result_name); call expect(p,')')
                if(result_name==p%prog%procedures(f)%name) call error(p,'Explicit RESULT must differ from function name')
            end if
            if(any(arg_names==result_name)) call error(p,'RESULT must differ from dummy names')
        end if
        call finish_line(p)
        do while(peek(p)=='use'.and.p%diag%code==0)
            call use_statement(p)
        end do
        local_none=.false.
        if(take(p,'implicit')) then
            if(take(p,'none'))then
                local_none=.true.
                call finish_line(p)
            else
                call implicit_real_procedure_statement(p,f)
            end if
        end if
        if(p%diag%code/=0)return
        if(external.and..not.local_none)then
            ! No IMPLICIT clause: apply the standard default map to local
            ! scalar data. Do not synthesize a source IMPLICIT REAL directive.
            p%prog%procedures(f)%implicit_real_kind=4
            p%prog%procedures(f)%implicit_real_line=p%prog%procedures(f)%line
        end if
        ns=p%prog%ns
        if(header_type/=0.and..not.sub.and.p%diag%code==0) then
            if(p%prog%ns==max_symbols) then
                call error(p,'Symbol limit exceeded'); return
            end if
            p%prog%ns=p%prog%ns+1; a=p%prog%ns
            p%prog%symbols(a)=symbol_t(name=result_name,typ=header_type,line=line,column=col,real_kind=header_kind)
            p%prog%symbols(a)%scope=f
            p%prog%symbols(a)%kind_expr=header_kind_expr
            if(header_type==ty_character) then
                p%prog%symbols(a)%character_len=header_kind
                p%prog%symbols(a)%length_expr=header_kind_expr
                p%prog%symbols(a)%kind_expr=0
                p%prog%symbols(a)%real_kind=4
                if(header_kind<0) call error(p,'Assumed-length CHARACTER function results are unsupported')
            end if
        end if
        ndimstat=0
        do while(p%diag%code==0)
            if(peek(p)=='dimension'.and.p%tokens(p%p+1)%text/='='.and. &
               p%tokens(p%p+1)%text/='(' .and.p%tokens(p%p+1)%text/='%'.and. &
               (p%tokens(p%p+1)%text/=':'.or.p%tokens(p%p+2)%text==':'))then
                if(.not.callback_caller_allowed(p%prog,f))then
                    call error(p,'Standalone DIMENSION requires an ordinary module SUBROUTINE');return
                end if
                if(ndimstat==size(dimstat))then
                    call error(p,'Standalone DIMENSION statement limit exceeded');return
                end if
                ndimstat=ndimstat+1;dimstat(ndimstat)=p%p
                do while(p%p<p%n.and.p%tokens(p%p)%kind/=tk_eol)
                    p%p=p%p+1
                end do
                call finish_line(p)
                cycle
            end if
            if(p%tokens(p%p+1)%text==':')exit
            if(peek(p)=='common'.and.(p%tokens(p%p+1)%kind==tk_name.or. &
                p%tokens(p%p+1)%text=='/'.or.p%tokens(p%p+1)%text=='//'))then
                call declare_blank_common(p,formals=arg_names(:nargs))
                cycle
            end if
            if(peek(p)=='interface'.and.p%tokens(p%p+1)%kind==tk_eol)then
                call inline_callback_dummy(p,f,m,arg_names(:nargs),formal_tokens(:nargs))
                cycle
            end if
            if(external.and.bare_external_start(p))then
                call declare_legacy_callback_external(p,f,arg_names(:nargs))
                cycle
            end if
            if(peek(p)=='procedure'.and.p%tokens(p%p+1)%text=='(')then
                call callback_dummy_declaration(p,f,m,arg_names(:nargs))
                cycle
            end if
            typ=declaration_type(p); if(typ==0) exit
            if(external)then
                call declaration(p,typ,procedure_result_name=result_name,legacy_external_formals=arg_names(:nargs), &
                                 procedure_formals=arg_names(:nargs))
            else
                call declaration(p,typ,procedure_result_name=result_name,procedure_formals=arg_names(:nargs))
            end if
        end do
        if(p%diag%code/=0) return
        spec_end=p%p
        do j=1,ndimstat
            p%p=dimstat(j)
            call standalone_dimension(p,arg_names(:nargs),formal_tokens(:nargs))
            if(p%diag%code/=0)return
        end do
        p%p=spec_end
        allocate(p%prog%procedures(f)%args(nargs))
        do j=1,nargs
            a=find_symbol(p,trim(arg_names(j)))
            if(a==0)then
                call mark_intentless_scalar_formal(p,f,formal_tokens(j),local_none,a)
            else if(p%prog%symbols(a)%scope/=f.or..not.p%prog%symbols(a)%is_dummy)then
                if(p%prog%symbols(a)%scope==f.and.p%prog%symbols(a)%is_pointer)then
                    p%prog%symbols(a)%is_dummy=.true.
                    if(.not.valid_intentless_pointer_dummy(p%prog,a,require_slot=.false.).and. &
                       .not.valid_intentless_owned_record_pointer(p%prog,a,require_slot=.false.).and. &
                       .not.required_real_pointer_dummy(p%prog,a,require_slot=.false.).and. &
                       .not.valid_numeric_resize_dummy(p%prog,a,f,require_slot=.false.)) &
                        p%prog%symbols(a)%is_dummy=.false.
                else
                    call mark_intentless_scalar_formal(p,f,formal_tokens(j),local_none,a)
                end if
            end if
            if(a==0) then
                call error(p,'Every dummy argument requires an INTENT declaration'); return
            end if
            if(.not.p%prog%symbols(a)%is_dummy.or.p%prog%symbols(a)%scope/=f) then
                call error(p,'Every dummy argument requires INTENT'); return
            end if
            if(elemental_prefix.and.p%prog%symbols(a)%rank/=0) then
                call error(p,'ELEMENTAL procedure dummy arguments must be scalar'); return
            end if
            p%prog%procedures(f)%args(j)=a
        end do
        if(.not.sub) then
            a=find_symbol(p,trim(result_name)); p%prog%procedures(f)%result_symbol=a
            if(a==0) then
                call error(p,'Function RESULT requires an explicit declaration'); return
            end if
            if(p%prog%symbols(a)%is_saved) call error(p,'Function RESULT cannot have SAVE or initialization')
            if(p%prog%symbols(a)%is_dummy.or.p%prog%symbols(a)%is_parameter.or. &
               p%prog%symbols(a)%scope/=f) call error(p,'Function RESULT must be mutable and local')
            if(elemental_prefix.and.p%prog%symbols(a)%rank/=0) &
                call error(p,'ELEMENTAL function RESULT must be scalar')
            if(p%prog%symbols(a)%rank>0.and. &
               (p%prog%symbols(a)%typ<ty_integer.or.p%prog%symbols(a)%typ>ty_complex))then
                if(.not.valid_flat_record_array_result(p%prog,f).and..not.pending_flat_result_bound(p,a)) &
                    call error(p,'Array function RESULT requires intrinsic element type or a supported rank-one record result')
            end if
        end if
        if(.not.sub)then
            do j=ns+1,p%prog%ns
                if(.not.p%prog%symbols(j)%is_pointer.or.is_derived_type(p%prog%symbols(j)%typ))cycle
                if(.not.valid_numeric_pointer_result(p%prog,j,f).and..not.valid_numeric_resize_dummy(p%prog,j,f))then
                    call error(p,'POINTER in a function requires a private owned RESULT and supported inputs');return
                end if
            end do
        end if
        do j=ns+1,p%prog%ns
            a=p%prog%symbols(j)%upper_expr
            if(mixed_record_size_bound_owner(p%prog,a,f,require_membership=.false.)/=0)then
                if(.not.valid_mixed_record_size_bound(p%prog,a,f,j))then
                    call error(p,'Mixed record SIZE automatic extent requires the declared required INOUT dummy');return
                end if
            end if
            if(valid_local_automatic_flat_record_vector(p%prog,j,f,require_membership=.false.))then
                if(.not.valid_local_automatic_flat_record_vector(p%prog,j,f))then
                    call error(p,'Automatic flat record extent requires SIZE of a required declared input vector');return
                end if
            end if
            if(valid_intentless_owned_record_pointer(p%prog,j,require_slot=.false.))then
                if(.not.valid_intentless_owned_record_pointer(p%prog,j))then
                    call error(p,'Owned record POINTER requires one unannotated dummy with otherwise required readonly arguments')
                    return
                end if
            end if
            if(p%prog%symbols(j)%is_dummy.and.p%prog%symbols(j)%is_pointer.and. &
               p%prog%symbols(j)%is_optional.and.p%prog%symbols(j)%dummy_intent==0)then
                if(.not.valid_optional_owned_integer_pointer_dummy(p%prog,j))then
                    call error(p,'OPTIONAL POINTER without INTENT requires the bounded fresh INTEGER output profile');return
                end if
            end if
            if(p%prog%symbols(j)%is_dummy.and..not.any(p%prog%procedures(f)%args==j)) &
                call error(p,'INTENT is only valid on a named dummy argument')
            if(p%prog%symbols(j)%name==p%prog%procedures(f)%name.and.j/=p%prog%procedures(f)%result_symbol) &
                call error(p,'A local variable cannot have the procedure name')
            if(p%prog%symbols(j)%typ==ty_character.and.p%prog%symbols(j)%is_dummy.and. &
               p%prog%symbols(j)%character_len<0.and.p%prog%symbols(j)%length_expr/=0) then
                if(.not.valid_character_length_dummy(p%prog,j)) &
                    call error(p,'Unsupported specification-length ALLOCATABLE CHARACTER dummy')
            end if
        end do
        if(p%diag%code/=0) return
        p%body_start(f)=p%p
        do k=p%p,p%n-2
            if(k>1) then
                if(p%tokens(k-1)%kind/=tk_eol) cycle
            end if
            if(p%tokens(k+1)%text==':')cycle
            if(p%tokens(k)%text=='contains') exit
            if(p%tokens(k)%text=='end')then
                if(p%tokens(k+1)%text==unit)exit
                if(p%tokens(k+1)%kind==tk_eol)exit
            end if
        end do
        if(k>p%n-2) then
            call error(p,'Expected END '//unit); return
        end if
        p%p=k; p%body_end(f)=k
        if(take(p,'contains')) then
            if(host/=0.or.(m==0.and..not.external).or.elemental_prefix) then
                call error(p,'Internal procedures require a non-ELEMENTAL module or external procedure host');return
            end if
            call finish_line(p)
            do while(p%diag%code==0.and.procedure_start(p))
                call procedure_specification(p,m,f)
            end do
            if(p%diag%code/=0) return
            k=p%p
        end if
        p%prog%procedures(f)%end_line=p%tokens(k)%line; p%prog%procedures(f)%end_column=p%tokens(k)%column
        call expect(p,'end')
        if(p%tokens(p%p)%kind/=tk_eol)call expect(p,unit)
        if(p%tokens(p%p)%kind==tk_name) then
            if(peek(p)/=trim(p%prog%procedures(f)%name)) call error(p,'END procedure name does not match')
            p%p=p%p+1
        end if
        call finish_line(p)
        if(external.and.p%diag%code==0)then
            if(.not.valid_standalone_external(p%prog,f,require_effects=.false.).and. &
               .not.weighted_callback_target_shape(p%prog,f))then
                if(sub)then
                    call fail(p%diag,'Unsupported standalone external SUBROUTINE dummy profile for '// &
                        trim(p%prog%procedures(f)%name),p%prog%procedures(f)%line,p%prog%procedures(f)%column)
                else
                    call fail(p%diag,'Unsupported standalone external FUNCTION result or dummy profile', &
                        p%prog%procedures(f)%line,p%prog%procedures(f)%column)
                end if
            end if
        end if
        p%scope=-m
        if(host>0) p%scope=host
    end subroutine
    logical function mark_legacy_assumed_shape(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,rank,f
        ok=.false.
        f=p%scope
        if(.not.intentless_scalar_procedure(p%prog,f))return
        if(.not.p%prog%procedures(f)%is_subroutine.or.standalone_external_procedure(p%prog%procedures(f)))return
        if(.not.any(formals==p%prog%symbols(s)%name))return
        ! Predict only entity-local rank2/3 colon-ended shapes with signed
        ! constant lower bounds, without consuming any source tokens.
        k=p%p
        do rank=1,3
            if(k>=p%n)return
            if(p%tokens(k)%text/=':')then
                if(p%tokens(k)%text=='+'.or.p%tokens(k)%text=='-')k=k+1
                if(k>=p%n)return
                if(p%tokens(k)%kind/=tk_integer)return
                k=k+1
            end if
            if(k>=p%n.or.p%tokens(k)%text/=':')return
            k=k+1
            select case(p%tokens(k)%text)
            case(')')
                if(rank<2)return
                p%prog%symbols(s)%is_dummy=.true.
                p%prog%symbols(s)%intentless_vector=.true.
                ok=.true.
                return
            case(',')
                k=k+1
            case default
                return
            end select
        end do
    end function

    logical function mark_legacy_border_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,m,n
        character(1)::op
        ok=.false.;k=p%p
        if(size(formals)/=4.or.k+7>p%n)return
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)).or. &
           p%prog%symbols(s)%name/=formals(4).or.p%prog%symbols(s)%typ/=ty_real.or.p%prog%symbols(s)%real_kind/=8)return
        if(p%tokens(k+1)%text/='+'.and.p%tokens(k+1)%text/='-')return
        op=p%tokens(k+1)%text
        if(p%tokens(k)%text/=formals(1).or.p%tokens(k+2)%text/='2'.or. &
           p%tokens(k+3)%text/=',')return
        if(p%tokens(k+4)%text/=formals(2).or.p%tokens(k+5)%text/=op.or.p%tokens(k+6)%text/='2'.or. &
           p%tokens(k+7)%text/=')')return
        m=find_symbol(p,formals(1));n=find_symbol(p,formals(2))
        if(m<1.or.n<1.or.m==n.or.p%diag%code/=0)return
        if(.not.valid_intentless_lead(p%prog,m,require_slot=.false.).or. &
           .not.valid_intentless_lead(p%prog,n,require_slot=.false.))return
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_sum_vector_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,a,b,n
        ok=.false.;k=p%p
        n=size(formals)
        if((n/=5.and.n/=6).or.k+3>p%n)return
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        associate(v=>p%prog%symbols(s))
        if(v%name/=formals(n).or.v%typ/=ty_real.or.v%real_kind/=8)return
        end associate
        if(p%tokens(k)%text/=formals(1).or.p%tokens(k+1)%text/='+'.or.p%tokens(k+2)%text/=formals(3))return
        if(p%tokens(k+3)%text/=')')then
            if(n==6.or.k+5>p%n)return
            if(p%tokens(k+3)%text/='-'.or.p%tokens(k+4)%text/='1'.or.p%tokens(k+5)%text/=')')return
        end if
        a=find_symbol(p,formals(1));b=find_symbol(p,formals(3))
        if(a<1.or.b<1.or.a==b.or.p%diag%code/=0)return
        if(.not.valid_intentless_lead(p%prog,a,require_slot=.false.).or. &
           .not.valid_intentless_lead(p%prog,b,require_slot=.false.))return
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_spacing_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,d
        ok=.false.;k=p%p
        if(size(formals)/=6.or.k+3>p%n)return
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        associate(v=>p%prog%symbols(s))
        if(v%name/=formals(2).or.v%typ/=ty_integer.or.v%real_kind/=4)return
        end associate
        if(p%tokens(k)%text/=formals(3).or.p%tokens(k+1)%text/='-'.or. &
           p%tokens(k+2)%text/='1'.or.p%tokens(k+3)%text/=')')return
        d=find_symbol(p,formals(3))
        if(d<1.or.p%diag%code/=0)return
        associate(v=>p%prog%symbols(d))
        if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%dummy_intent/=0.or. &
           v%is_parameter.or.(v%is_dummy.neqv.v%intentless_lead))return
        v%is_dummy=.true.;v%intentless_lead=.true.
        end associate
        if(.not.valid_intentless_lead(p%prog,d,require_slot=.false.))then
            call error(p,'Shifted array extent requires a prior readonly INTEGER formal');return
        end if
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_histogram_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,d,slot
        ok=.false.;k=p%p
        if((size(formals)/=6.and.size(formals)/=7).or.k+5>p%n)return
        slot=merge(5,3,size(formals)==6)
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        associate(v=>p%prog%symbols(s))
        if(v%name/=formals(6).or.v%typ/=ty_integer.or.v%real_kind/=4)return
        end associate
        if(any([p%tokens(k)%text/='0',p%tokens(k+1)%text/=':',p%tokens(k+2)%text/=formals(slot), &
                p%tokens(k+3)%text/='+',p%tokens(k+4)%text/='1',p%tokens(k+5)%text/=')']))return
        d=find_symbol(p,formals(slot))
        if(d<1.or.p%diag%code/=0)return
        associate(v=>p%prog%symbols(d))
        if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%dummy_intent/=0.or. &
           v%is_parameter.or.(v%is_dummy.neqv.v%intentless_lead))return
        v%is_dummy=.true.;v%intentless_lead=.true.
        end associate
        if(.not.valid_intentless_lead(p%prog,d,require_slot=.false.))then
            call error(p,'Shifted array extent requires a prior readonly INTEGER formal');return
        end if
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_augmented_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,j,d,lead(2)
        ok=.false.;k=p%p
        if(size(formals)/=3.and.size(formals)/=4)return
        if(k+3>p%n)return
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        if(p%prog%symbols(s)%name/=formals(3).or.p%prog%symbols(s)%typ/=ty_real.or. &
           p%prog%symbols(s)%real_kind/=8)return
        if(size(formals)==3.or.p%tokens(k+1)%text=='*')then
            if(p%tokens(k)%text/=formals(1).or.p%tokens(k+1)%text/='*'.or. &
               p%tokens(k+2)%text/=formals(2).or.p%tokens(k+3)%text/=')')return
        else
            if(k+5>p%n)return
            if(p%tokens(k)%text/=formals(1).or.p%tokens(k+1)%text/=','.or.p%tokens(k+2)%text/=formals(1).or. &
               p%tokens(k+3)%text/='+'.or.p%tokens(k+4)%text/=formals(2).or.p%tokens(k+5)%text/=')')return
        end if
        do j=1,2
            d=find_symbol(p,formals(j))
            if(d<1.or.p%diag%code/=0)return
            associate(v=>p%prog%symbols(d))
            if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or. &
               v%is_parameter.or.v%dummy_intent/=0.or.(v%is_dummy.neqv.v%intentless_lead))return
            end associate
            lead(j)=d
        end do
        do j=1,2
            p%prog%symbols(lead(j))%is_dummy=.true.
            p%prog%symbols(lead(j))%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,lead(j),require_slot=.false.))then
                call error(p,'Augmented extent requires prior readonly INTEGER formals');return
            end if
        end do
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_padded_vector_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::i,k,j,axes(5)
        character(:),allocatable::spec,expected
        ok=.false.;k=p%p
        if(size(formals)/=6.or.k+17>p%n)return
        if(.not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        if(p%prog%symbols(s)%name/=formals(6).or.p%prog%symbols(s)%typ/=ty_real.or.p%prog%symbols(s)%real_kind/=8)return
        expected=trim(formals(3))//'+('//trim(formals(1))//'-1)*('//trim(formals(4))//'+1)+1+'//trim(formals(5))//')'
        spec=''
        do j=0,17
            spec=spec//p%tokens(k+j)%text
        end do
        if(spec/=expected)return
        axes=0
        do i=1,5
            if(i==2)cycle
            j=find_symbol(p,formals(i))
            if(j<1.or.p%diag%code/=0)return
            associate(v=>p%prog%symbols(j))
            if(v%scope/=p%scope.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%rank/=0.or.v%dummy_intent/=0.or. &
               v%is_parameter.or.(v%is_dummy.neqv.v%intentless_lead))return
            end associate
            axes(i)=j
        end do
        do i=1,5
            j=axes(i)
            if(j==0)cycle
            p%prog%symbols(j)%is_dummy=.true.
            p%prog%symbols(j)%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,j,require_slot=.false.))then
                call error(p,'Padded array extent requires typed readonly INTEGER formals');return
            end if
        end do
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_expand_shape_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::axis,k,lead(6),j,r
        character(1)::closing
        ok=.false.
        if(size(formals)==4.and.p%p+3<=p%n)then
            k=p%p
            if(p%prog%symbols(s)%name==formals(4).and.p%prog%symbols(s)%typ==ty_real.and. &
               p%prog%symbols(s)%real_kind==8.and.standalone_external_subroutine(p%prog%procedures(p%scope)).and. &
               p%tokens(k+1)%text=='*'.and.p%tokens(k+3)%text==')')then
                if((p%tokens(k)%text==formals(3).and.p%tokens(k+2)%text==formals(1)).or. &
                   (p%tokens(k)%text==formals(1).and.p%tokens(k+2)%text==formals(3)))then
                    lead(1)=find_symbol(p,formals(1));lead(2)=find_symbol(p,formals(3))
                    if(any(lead(:2)<1).or.p%diag%code/=0)return
                    do j=1,2
                        associate(v=>p%prog%symbols(lead(j)))
                        if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or. &
                           v%dummy_intent/=0.or.(v%is_dummy.neqv.v%intentless_lead).or.v%is_parameter.or. &
                           v%is_saved.or.v%is_optional.or.v%is_pointer.or.v%is_allocatable.or.v%is_target)return
                        end associate
                    end do
                    do j=1,2
                        p%prog%symbols(lead(j))%is_dummy=.true.
                        p%prog%symbols(lead(j))%intentless_lead=.true.
                        if(.not.valid_intentless_lead(p%prog,lead(j),require_slot=.false.))then
                            call error(p,'Product extent needs prior readonly INTEGER formals');return
                        end if
                    end do
                    p%prog%symbols(s)%is_dummy=.true.
                    p%prog%symbols(s)%intentless_vector=.true.
                    ok=.true.;return
                end if
            end if
        end if
        if(size(formals)==7)then
            if(p%p+7>p%n)return
            if(p%prog%symbols(s)%name/=formals(7).or.p%prog%symbols(s)%typ/=ty_real.or. &
               p%prog%symbols(s)%real_kind/=8.or..not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
            k=p%p
            if(p%tokens(k)%text/=formals(1).or.p%tokens(k+1)%text/='*'.or.p%tokens(k+2)%text/=formals(4).or. &
               p%tokens(k+3)%text/=',')return
            if(p%tokens(k+4)%text/=formals(2).or.p%tokens(k+5)%text/='*'.or.p%tokens(k+6)%text/=formals(5).or. &
               p%tokens(k+7)%text/=')')return
            lead(1)=find_symbol(p,formals(1));lead(2)=find_symbol(p,formals(2))
            lead(3)=find_symbol(p,formals(4));lead(4)=find_symbol(p,formals(5))
            if(any(lead(:4)<1).or.p%diag%code/=0)return
            ! Both input matrices have already established their dimensions.
            do j=1,4
                if(count(lead(:4)==lead(j))/=1)return
                if(.not.valid_intentless_lead(p%prog,lead(j),require_slot=.false.))return
            end do
            p%prog%symbols(s)%is_dummy=.true.
            p%prog%symbols(s)%intentless_vector=.true.
            ok=.true.;return
        end if
        r=(size(formals)-2)/2
        if(r<1.or.r>3.or.size(formals)/=2*r+2)return
        if(p%p+14*r-1>p%n)return
        if(p%prog%symbols(s)%name/=formals(2*r+2).or.p%prog%symbols(s)%typ/=ty_real.or. &
           p%prog%symbols(s)%real_kind/=8.or..not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        do axis=1,r
            k=p%p+14*(axis-1);closing=','
            if(axis==r)closing=')'
            if(p%tokens(k)%text/='('.or.p%tokens(k+1)%text/=formals(axis).or.p%tokens(k+2)%text/='-'.or. &
               p%tokens(k+3)%text/='1'.or.p%tokens(k+4)%text/=')'.or.p%tokens(k+5)%text/='*'.or. &
               p%tokens(k+6)%text/='('.or.p%tokens(k+7)%text/=formals(axis+r+1).or.p%tokens(k+8)%text/='+'.or. &
               p%tokens(k+9)%text/='1'.or.p%tokens(k+10)%text/=')'.or.p%tokens(k+11)%text/='+'.or. &
               p%tokens(k+12)%text/='1'.or.p%tokens(k+13)%text/=closing)return
            lead(axis)=find_symbol(p,formals(axis))
            lead(axis+r)=find_symbol(p,formals(axis+r+1))
        end do
        if(any(lead(:2*r)<1).or.any(lead(:2*r)==s).or.p%diag%code/=0)return
        do j=1,2*r
            associate(v=>p%prog%symbols(lead(j)))
            if(count(lead(:2*r)==lead(j))/=1.or.v%scope/=p%scope.or.v%lexical_block/=0.or. &
               v%typ/=ty_integer.or.v%real_kind/=4.or.v%rank/=0.or.v%is_optional.or.v%is_parameter.or. &
               (v%is_dummy.neqv.v%intentless_lead))return
            end associate
        end do
        do j=1,2*r
            p%prog%symbols(lead(j))%is_dummy=.true.
            p%prog%symbols(lead(j))%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,lead(j),require_slot=.false.))then
                call error(p,'Compound explicit extent requires prior typed readonly INTEGER header formals');return
            end if
        end do
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_function_mixed_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::i,j,k,d,indices(3)
        ok=.false.;k=p%p;indices=0
        if(p%prog%procedures(p%scope)%is_subroutine.or.size(formals)<2)return
        associate(v=>p%prog%symbols(s))
        if((v%typ/=ty_real.and.v%typ/=ty_integer).or..not.any(v%real_kind==[4,8]))return
        end associate
        if(.not.any(formals(2:)==p%prog%symbols(s)%name))return
        do i=1,3
            if(k+1>p%n.or.p%tokens(k)%kind/=tk_name)return
            if(.not.any(formals==p%tokens(k)%text))return
            d=find_symbol(p,p%tokens(k)%text)
            if(p%diag%code/=0.or.d<1.or.d==s)return
            associate(v=>p%prog%symbols(d))
            if(v%scope/=p%scope.or.v%lexical_block/=0.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or. &
               v%is_parameter.or.v%is_optional.or.v%is_saved.or.v%is_target.or.v%is_pointer.or.v%is_allocatable.or. &
               v%dummy_intent/=0.or.(v%is_dummy.neqv.v%intentless_lead))return
            end associate
            indices(i)=d
            if(p%tokens(k+1)%text==')')exit
            if(i==3.or.p%tokens(k+1)%text/=',')return
            k=k+2
        end do
        do j=1,i
            d=indices(j)
            p%prog%symbols(d)%is_dummy=.true.
            p%prog%symbols(d)%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,d,require_slot=.false.))then
                call error(p,'Legacy array extent requires a prior readonly INTEGER formal');return
            end if
        end do
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_shifted_vector_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,n,axis,nargs
        ok=.false.
        k=p%p;nargs=size(formals)
        if(k+3>p%n.or..not.standalone_external_subroutine(p%prog%procedures(p%scope)))return
        if(nargs/=4.and.nargs/=3)return
        axis=merge(2,3,nargs==4)
        associate(v=>p%prog%symbols(s))
        if(v%name/=formals(axis).or.v%typ/=ty_real.or.v%real_kind/=8)return
        end associate
        if(p%tokens(k)%text/=formals(1).or.p%tokens(k+1)%text/='+'.or. &
           p%tokens(k+2)%kind/=tk_integer.or.p%tokens(k+2)%text/='1'.or.p%tokens(k+3)%text/=')')return
        n=find_symbol(p,formals(1))
        if(n<1.or.n==s.or.p%diag%code/=0)return
        associate(v=>p%prog%symbols(n))
        if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%lexical_block/=0.or. &
           v%is_parameter.or.v%is_optional.or.v%is_saved.or.v%is_pointer.or.v%is_target.or.v%is_allocatable.or. &
           v%dummy_intent/=0.or.(v%is_dummy.neqv.v%intentless_lead))return
        v%is_dummy=.true.;v%intentless_lead=.true.
        end associate
        if(.not.valid_intentless_lead(p%prog,n,require_slot=.false.))then
            call error(p,'Shifted workspace extent requires a prior readonly INTEGER formal');return
        end if
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    logical function mark_legacy_external_explicit_prefix(p,s,formals) result(ok)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::k,k0,lead,leads(6),nlead,rank,j
        logical::colon,named_matrix,constant_lead,function_matrix,fixed_small_square
        character(63)::name
        ok=.false.
        if(p%p+2>=p%n.or.p%scope<=0)return
        if(module_explicit_subroutine(p%prog,p%scope))then
            if(.not.any(p%prog%symbols(s)%typ==[ty_real,ty_integer]))return
        else
        if(.not.standalone_external_procedure(p%prog%procedures(p%scope)))return
        if(mark_legacy_function_mixed_prefix(p,s,formals))then
            ok=.true.;return
        end if
        function_matrix=.false.
        if((size(formals)==3.or.size(formals)==4).and.p%p+3<=p%n)then
            function_matrix=.not.p%prog%procedures(p%scope)%is_subroutine.and. &
                p%prog%symbols(s)%typ==ty_real.and.p%prog%symbols(s)%real_kind==8.and. &
                any(formals(3:)==p%prog%symbols(s)%name).and.p%tokens(p%p)%text==formals(1).and. &
                p%tokens(p%p+1)%text==','.and.p%tokens(p%p+2)%text==formals(2).and.p%tokens(p%p+3)%text==')'
        end if
        if(size(formals)==2.and.p%p+3<=p%n)then
            function_matrix=.not.p%prog%procedures(p%scope)%is_subroutine.and. &
                p%prog%symbols(s)%typ==ty_real.and.p%prog%symbols(s)%real_kind==8.and. &
                formals(2)==p%prog%symbols(s)%name.and.p%tokens(p%p)%text==formals(1).and. &
                p%tokens(p%p+1)%text==','.and.p%tokens(p%p+2)%text==formals(1).and.p%tokens(p%p+3)%text==')'
        end if
        fixed_small_square=.false.
        if(size(formals)==1.and.p%p+3<=p%n)then
            fixed_small_square=.not.p%prog%procedures(p%scope)%is_subroutine.and. &
                p%prog%symbols(s)%typ==ty_real.and.p%prog%symbols(s)%real_kind==8.and. &
                p%prog%symbols(s)%name==formals(1).and.p%tokens(p%p)%kind==tk_integer.and. &
                (p%tokens(p%p)%text=='2'.or.p%tokens(p%p)%text=='3'.or.p%tokens(p%p)%text=='4'.or. &
                 p%tokens(p%p)%text=='5').and.p%tokens(p%p+1)%text==','.and. &
                p%tokens(p%p+2)%text==p%tokens(p%p)%text.and.p%tokens(p%p+3)%text==')'
        end if
        if(.not.p%prog%procedures(p%scope)%is_subroutine.and..not.function_matrix.and..not.fixed_small_square)then
            if(p%prog%symbols(s)%typ==ty_real.and.p%prog%symbols(s)%real_kind==8)then
                ! Fixed ordinary read-only REAL(8) vector function lane:
                ! expose no dynamic extent slot and consume no syntax here.
                if(size(formals)<1.or.size(formals)>2.or.p%tokens(p%p+1)%text/=')')return
                if(.not.any(formals==p%prog%symbols(s)%name))return
                if(p%tokens(p%p)%kind==tk_name)then
                    lead=find_symbol(p,p%tokens(p%p)%text)
                    if(lead<1.or.lead==s.or.p%diag%code/=0)return
                    associate(v=>p%prog%symbols(lead))
                    if(v%scope/=p%scope.or.v%lexical_block/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or. &
                       v%rank/=0.or..not.v%is_parameter.or..not.v%parameter_ready.or.v%is_dummy)return
                    end associate
                else if(p%tokens(p%p)%kind/=tk_integer)then
                    return
                end if
                p%prog%symbols(s)%is_dummy=.true.
                p%prog%symbols(s)%intentless_vector=.true.
                ok=.true.;return
            end if
            ! Preserve the two-formal INTEGER(n) leaf-function profile.
            if(size(formals)/=2.or.p%prog%symbols(s)%typ/=ty_integer.or.p%prog%symbols(s)%real_kind/=4)return
            if(p%prog%symbols(s)%name/=formals(2).or.p%tokens(p%p)%text/=formals(1).or.p%tokens(p%p+1)%text/=')')return
        end if
        if(standalone_external_subroutine(p%prog%procedures(p%scope)).and. &
           (size(formals)<=2.or.size(formals)==4).and. &
           p%prog%symbols(s)%typ==ty_real.and.p%prog%symbols(s)%real_kind==8.and. &
           p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text==')')then
            ! Fixed local named constant, not a dynamic leading formal.
            lead=find_symbol(p,p%tokens(p%p)%text)
            if(lead>0.and.lead/=s.and.p%diag%code==0)then
                associate(v=>p%prog%symbols(lead))
                if(v%scope==p%scope.and.v%lexical_block==0.and.v%typ==ty_integer.and.v%real_kind==4.and. &
                   v%rank==0.and.v%is_parameter.and.v%parameter_ready.and..not.v%is_dummy)then
                    p%prog%symbols(s)%is_dummy=.true.
                    p%prog%symbols(s)%intentless_vector=.true.
                    ok=.true.;return
                end if
                end associate
            end if
        end if
        if(mark_legacy_border_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_sum_vector_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_shifted_vector_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_spacing_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_histogram_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_augmented_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_padded_vector_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(mark_legacy_expand_shape_prefix(p,s,formals))then
            ok=.true.;return
        end if
        if(p%diag%code/=0)return
        end if ! standalone special profiles
        k=p%p;rank=1;nlead=0;colon=.false.
        named_matrix=.false.
        if(size(formals)>=2.and.size(formals)<=4.and.k+3<=p%n)then
            named_matrix=p%prog%procedures(p%scope)%is_subroutine.and. &
                p%prog%symbols(s)%name==formals(2).and.p%prog%symbols(s)%typ==ty_real.and. &
                p%prog%symbols(s)%real_kind==8.and.p%tokens(k)%kind==tk_name.and. &
                p%tokens(k+1)%text==','.and.p%tokens(k+2)%text==formals(1).and.p%tokens(k+3)%text==')'
        end if
        ! No token consumption or symbol mutation until the entire finite
        ! shape matches: each bound is a signed literal or bare formal.
        do j=1,6
            if(k+1>p%n)return
            if(module_explicit_subroutine(p%prog,p%scope).and.rank==2.and..not.colon.and. &
               p%tokens(k)%text=='*'.and.p%tokens(k+1)%text==')')then
                k=k+1
                exit ! The normal dummy parser records and validates the star.
            end if
            k0=k
            if(p%tokens(k)%text=='+'.or.p%tokens(k)%text=='-')k=k+1
            if(k+1>p%n)return
            if(p%tokens(k)%kind==tk_name.and.k==k0)then
                name=p%tokens(k)%text
                constant_lead=named_matrix.and.j==1.and..not.any(formals==name)
                if(.not.any(formals==name).and..not.constant_lead)return
                lead=find_symbol(p,name)
                if(lead<=0.or.lead==s.or.p%diag%code/=0)return
                associate(v=>p%prog%symbols(lead))
                if(v%scope/=p%scope.or.v%lexical_block/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%rank/=0.or. &
                   v%is_optional.or.(v%is_dummy.neqv.v%intentless_lead))return
                if(constant_lead)then
                    if(.not.v%is_parameter.or..not.v%parameter_ready.or.v%is_dummy)return
                else
                    if(v%is_parameter)return
                    nlead=nlead+1;leads(nlead)=lead
                end if
                end associate
            else if(p%tokens(k)%kind/=tk_integer)then
                return
            end if
            k=k+1
            select case(p%tokens(k)%text)
            case(':')
                if(colon.or.module_explicit_subroutine(p%prog,p%scope))return
                ! A rank-one nondefault lower endpoint is admitted only
                ! when written as a literal. Ranked shape proof follows.
                colon=.true.
            case(',')
                rank=rank+1
                if(rank>3)return
                colon=.false.
            case(')')
                if(rank==1.and.colon)then
                    if(p%tokens(p%p)%kind==tk_name)return
                end if
                exit
            case default
                return
            end select
            k=k+1
        end do
        if(k>p%n.or.p%tokens(k)%text/=')')return
        if(.not.legacy_explicit_payload_type(p%prog%symbols(s)%typ,p%prog%symbols(s)%real_kind,rank))return
        if(p%prog%symbols(s)%typ==ty_character)then
            if(p%prog%symbols(s)%character_len/=-1.or.p%prog%symbols(s)%kind_expr/=0.or. &
               p%prog%symbols(s)%length_expr/=0.or.p%prog%symbols(s)%deferred_character)return
        end if
        do j=1,nlead
            lead=leads(j)
            p%prog%symbols(lead)%is_dummy=.true.
            p%prog%symbols(lead)%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,lead,require_slot=.false.))then
                call error(p,'Legacy explicit extent requires a prior typed readonly INTEGER header formal');return
            end if
        end do
        p%prog%symbols(s)%is_dummy=.true.
        p%prog%symbols(s)%intentless_vector=.true.
        ok=.true.
    end function

    ! Recognize local work declared before the array formal that uses the
    ! same extent. The complete procedure verifier still requires a genuine
    ! dummy-array use of each legacy lead, with its read-only proof.
    subroutine mark_early_legacy_scratch_bounds(p,s,formals)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        character(*),intent(in)::formals(:)
        integer::axes(2),k,j,d
        logical::real_workspace
        if(p%scope<=0.or.p%lexical_block/=0)return
        if(.not.standalone_external_procedure(p%prog%procedures(p%scope)))return
        associate(v=>p%prog%symbols(s))
        if(any(formals==v%name))return
        real_workspace=v%typ==ty_real.and.v%real_kind==8
        if(.not.((v%typ==ty_real.and.v%real_kind==8).or. &
                 (v%typ==ty_integer.and.any(v%real_kind==[4,8]))))return
        end associate
        k=p%p;axes=0
        do j=1,2
            if(k+1>=p%n.or.p%tokens(k)%kind/=tk_name)return
            if(.not.any(formals==p%tokens(k)%text))return
            d=find_symbol(p,p%tokens(k)%text)
            if(p%diag%code/=0.or.d<1.or.d==s)return
            associate(v=>p%prog%symbols(d))
            if(v%scope/=p%scope.or.v%rank/=0.or.v%typ/=ty_integer.or.v%real_kind/=4.or.v%lexical_block/=0.or. &
               v%is_parameter.or.v%is_optional.or.v%is_saved.or.v%is_pointer.or.v%is_target.or.v%is_allocatable.or. &
               v%dummy_intent/=0.or.(v%is_dummy.neqv.v%intentless_lead))return
            end associate
            axes(j)=d
            if(j==1.and.real_workspace.and.size(formals)>=2.and.k+3<=p%n)then
                if(standalone_external_subroutine(p%prog%procedures(p%scope)).and.p%tokens(k)%text==formals(1).and. &
                   p%tokens(k+1)%text=='+'.and.p%tokens(k+2)%kind==tk_integer.and. &
                   p%tokens(k+2)%text=='1'.and.p%tokens(k+3)%text==')')then
                    k=k+2;exit
                end if
            end if
            if(p%tokens(k+1)%text==')')exit
            if(j==2.or.p%tokens(k+1)%text/=',')return
            k=k+2
        end do
        if(p%tokens(k+1)%text/=')')return
        do j=1,2
            d=axes(j)
            if(d==0)cycle
            p%prog%symbols(d)%is_dummy=.true.
            p%prog%symbols(d)%intentless_lead=.true.
            if(.not.valid_intentless_lead(p%prog,d,require_slot=.false.))then
                call error(p,'Early workspace bound requires a prior readonly INTEGER formal');return
            end if
        end do
    end subroutine

    subroutine mark_intentless_scalar_formal(p,f,token,local_none,s)
        type(parser_t),intent(inout)::p
        integer,intent(in)::f,token
        logical,intent(in)::local_none
        integer,intent(inout)::s
        integer::m,t,k
        character(63)::name
        if(.not.intentless_scalar_procedure(p%prog,f))return
        m=p%prog%procedures(f)%module_id
        if(s>0)then
            if(p%prog%symbols(s)%scope/=f)s=0
        end if
        if(s==0)then
            if(local_none.or..not.callback_caller_allowed(p%prog,f))return
            name=p%tokens(token)%text
            t=ty_real;k=4
            if(name(1:1)>='i'.and.name(1:1)<='n')then
                if(p%prog%module_implicit_none(m))return
                t=ty_integer
            else if(p%prog%procedures(f)%implicit_real_kind/=0)then
                k=p%prog%procedures(f)%implicit_real_kind
            else if(p%prog%module_implicit_none(m))then
                return
            end if
            if(p%prog%ns>=max_symbols)then
                call error(p,'Symbol limit exceeded');return
            end if
            s=p%prog%ns+1;p%prog%ns=s
            p%prog%symbols(s)=symbol_t(name=name,scope=f,typ=t,real_kind=k,is_public=.false., &
                line=p%tokens(token)%line,column=p%tokens(token)%column,intentless_scalar_implicit=.true.)
        end if
        associate(v=>p%prog%symbols(s))
        if(v%is_dummy.or.v%dummy_intent/=0)return
        v%is_dummy=.true.;v%intentless_scalar=.true.
        if(.not.valid_intentless_scalar(p%prog,s,require_slot=.false.))then
            v%is_dummy=.false.;v%intentless_scalar=.false.
        end if
        end associate
    end subroutine

    subroutine classify_intentless_scalars(p)
        type(parser_t),intent(inout)::p
        integer::s,n
        n=0
        do s=1,p%prog%ns
            if(.not.p%prog%symbols(s)%intentless_scalar)cycle
            n=n+1
            if(n>32)then
                call error(p,'Scalar dummy without INTENT limit exceeded (32)');return
            end if
            p%prog%symbols(s)%intentless_effect=prove_intentless_scalar(p%prog,s)
            if(p%prog%symbols(s)%intentless_effect==0)then
                if(p%prog%procedures(p%prog%symbols(s)%scope)%is_subroutine)then
                    call fail(p%diag,'Scalar dummy without INTENT requires a checked leaf with local scalar assignments', &
                        p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                else
                    call fail(p%diag,'Scalar FUNCTION dummy without INTENT requires a checked scalar leaf', &
                        p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                end if
                return
            end if
        end do
    end subroutine

    subroutine standalone_dimension(p,formals,formal_tokens)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::formals(:)
        integer,intent(in)::formal_tokens(:)
        character(63)::name
        integer::s,entity
        logical::dummy
        call expect(p,'dimension')
        if(peek(p)=='::')p%p=p%p+1
        do while(p%diag%code==0)
            entity=p%p
            call read_name(p,name)
            if(p%diag%code/=0)return
            s=find_symbol(p,trim(name))
            dummy=any(formals==name)
            if(s<1.and.dummy)call implicit_vector_type()
            if(.not.dummy)then
                if(s<1)then
                    call implicit_local_array_type()
                else if(p%prog%symbols(s)%scope/=p%scope)then
                    call implicit_local_array_type()
                end if
            end if
            if(p%diag%code/=0)return
            if(s<1)then
                call missing_type_or_intent();return
            end if
            associate(v=>p%prog%symbols(s))
            if(v%scope==p%scope.and.v%lexical_block==0.and.dummy.and..not.v%is_dummy.and.v%dummy_intent==0.and. &
               v%rank==0.and..not.p%prog%procedures(p%scope)%is_recursive.and.peek(p)=='(')then
                if(intentless_dimension_shape())then
                    v%is_dummy=.true.;v%intentless_vector=.true.
                end if
            end if
            if(v%scope/=p%scope.or.v%lexical_block/=0.or.(v%is_dummy.neqv.dummy))then
                call missing_type_or_intent();return
            end if
            if(v%dimension_line/=0.or.v%rank/=0)then
                call error_at_entity('Duplicate DIMENSION for '//trim(name));return
            end if
            if(v%is_optional.or.v%is_allocatable.or.v%is_pointer.or.v%is_target.or.v%is_parameter.or.v%is_saved.or. &
               v%initializer_expr/=0.or.(v%typ/=ty_integer.and.v%typ/=ty_real))then
                call error_at_entity('Standalone DIMENSION requires plain INTEGER or REAL storage');return
            end if
            if(.not.v%implicit_dimension_local.and.(v%line>p%tokens(entity)%line.or. &
               (v%line==p%tokens(entity)%line.and.v%column>=p%tokens(entity)%column)))then
                call error_at_entity('Standalone DIMENSION requires a preceding explicit type declaration: '//trim(name));return
            end if
            v%dimension_line=p%tokens(entity)%line;v%dimension_column=p%tokens(entity)%column
            end associate
            if(p%prog%symbols(s)%intentless_vector)call mark_legacy_leader()
            if(p%diag%code/=0)return
            call expect(p,'(')
            if(p%diag%code/=0)return
            if(dummy)then
                call dummy_shape(p,s)
            else
                call array_shape(p,s)
            end if
            if(p%diag%code/=0)return
            associate(v=>p%prog%symbols(s))
            if(v%rank<1.or.v%rank>2.or.v%assumed_shape.or.(.not.dummy.and.v%is_automatic))then
                call error_at_entity('Standalone DIMENSION requires a bounded rank-one or rank-two explicit or assumed-size shape');return
            end if
            end associate
            if(.not.take(p,','))exit
        end do
        call finish_line(p)
    contains
        logical function intentless_dimension_shape() result(ok)
            ok=.false.
            if(peek(p)/='('.or.p%p+2>=p%n)return
            if(p%tokens(p%p+1)%text=='*'.and.p%tokens(p%p+2)%text==')')then
                ok=.true.;return
            end if
            if(p%p+4>=p%n)return
            if(p%tokens(p%p+1)%kind/=tk_name.and.p%tokens(p%p+1)%kind/=tk_integer)return
            ok=p%tokens(p%p+2)%text==','.and.p%tokens(p%p+3)%text=='*'.and.p%tokens(p%p+4)%text==')'
        end function

        subroutine mark_legacy_leader()
            integer::lead,start,f,m,j,anchor
            character(len=:),allocatable::lead_name
            if(.not.intentless_dimension_shape())return
            start=p%p+1
            if(p%tokens(start)%kind/=tk_name)return
            lead_name=p%tokens(start)%text
            if(.not.any(formals==lead_name))return
            lead=find_symbol(p,lead_name)
            if(lead<1)then
                f=p%scope;m=p%prog%procedures(f)%module_id
                if(m<1.or.m>max_modules)return
                if(p%prog%module_implicit_none(m))return
                if(p%prog%procedures(f)%implicit_real_kind==0.or.len(lead_name)<1)return
                if(lead_name(:1)<'i'.or.lead_name(:1)>'n')return
                do j=1,size(formals)
                    if(formals(j)==lead_name)exit
                end do
                if(j>size(formal_tokens))return
                anchor=formal_tokens(j)
                if(p%tokens(anchor)%line<p%prog%procedures(f)%line.or. &
                    p%tokens(anchor)%line>=p%prog%procedures(f)%implicit_real_line)return
                if(p%prog%ns>=max_symbols)then
                    call error_at_entity('Symbol limit exceeded');return
                end if
                lead=p%prog%ns+1;p%prog%ns=lead
                p%prog%symbols(lead)=symbol_t(name=lead_name,scope=f,typ=ty_integer,real_kind=4,is_dummy=.true., &
                    intentless_lead=.true.,intentless_lead_implicit=.true., &
                    line=p%tokens(anchor)%line,column=p%tokens(anchor)%column)
                return
            end if
            associate(q=>p%prog%symbols(lead))
            if(q%scope/=p%scope.or.q%lexical_block/=0.or.q%is_dummy.or.q%dummy_intent/=0.or. &
               q%typ/=ty_integer.or.q%rank/=0.or.q%real_kind/=4)return
            if(q%line>=p%tokens(entity)%line)return
            q%is_dummy=.true.;q%intentless_lead=.true.
            end associate
            if(.not.valid_intentless_lead(p%prog,lead,require_slot=.false.)) &
                call error_at_entity('Legacy leading bound requires a required plain INTEGER formal')
        end subroutine

        subroutine implicit_local_array_type()
            integer::f,m,k,t
            f=p%scope;m=p%prog%procedures(f)%module_id
            k=p%prog%procedures(f)%implicit_real_kind
            if((k/=4.and.k/=8).or.m<1.or.m>max_modules)return
            if(p%tokens(entity)%line<=p%prog%procedures(f)%implicit_real_line)return
            t=ty_real
            if(name(1:1)>='i'.and.name(1:1)<='n')then
                if(p%prog%module_implicit_none(m))then
                    call error_at_entity('Implicit INTEGER DIMENSION local requires inherited default INTEGER typing');return
                end if
                t=ty_integer;k=4
            end if
            if(p%prog%ns>=max_symbols)then
                call error_at_entity('Symbol limit exceeded');return
            end if
            s=p%prog%ns+1;p%prog%ns=s
            p%prog%symbols(s)=symbol_t(name=name,scope=f,typ=t,real_kind=k,is_public=.false., &
                line=p%tokens(entity)%line,column=p%tokens(entity)%column,implicit_dimension_local=.true.)
        end subroutine

        subroutine implicit_vector_type()
            integer::f,k,j,header
            f=p%scope
            k=p%prog%procedures(f)%implicit_real_kind
            if((k/=4.and.k/=8).or.p%prog%procedures(f)%is_recursive)return
            if(name(1:1)>='i'.and.name(1:1)<='n')return
            if(.not.intentless_dimension_shape())return
            do j=1,size(formals)
                if(formals(j)==name)exit
            end do
            if(j>size(formal_tokens))return
            header=formal_tokens(j)
            if(p%tokens(header)%line<p%prog%procedures(f)%line.or. &
               p%tokens(header)%line>=p%prog%procedures(f)%implicit_real_line)return
            if(p%tokens(entity)%line<=p%prog%procedures(f)%implicit_real_line)return
            if(p%prog%ns>=max_symbols)then
                call error_at_entity('Symbol limit exceeded');return
            end if
            s=p%prog%ns+1;p%prog%ns=s
            p%prog%symbols(s)=symbol_t(name=name,scope=f,typ=ty_real,real_kind=k,is_dummy=.true., &
                intentless_vector=.true.,intentless_implicit=.true.,line=p%tokens(header)%line,column=p%tokens(header)%column)
        end subroutine

        subroutine missing_type_or_intent()
            if(dummy)then
                call error_at_entity('Standalone DIMENSION dummy requires an explicit type and INTENT: '//trim(name))
            else
                call error_at_entity('Standalone DIMENSION local requires an explicit INTEGER or REAL type: '//trim(name))
            end if
        end subroutine
        subroutine error_at_entity(message)
            character(*),intent(in)::message
            p%p=entity
            call error(p,message)
        end subroutine
    end subroutine

    logical function explicit_function_array_spec(p) result(ok)
        type(parser_t),intent(in)::p
        integer::j,level
        ok=.false.
        if(p%scope<1)return
        associate(q=>p%prog%procedures(p%scope))
        if(q%is_subroutine.or.q%is_elemental.or.q%is_pure.or.q%is_simple)return
        end associate
        level=0
        do j=p%p,p%n-1
            if(p%tokens(j)%kind==tk_eol)return
            select case(p%tokens(j)%text)
            case('(')
                level=level+1
            case(')')
                if(level==0)then
                    ok=.true.;return
                end if
                level=level-1
            case(':','*')
                if(level/=0)cycle
                if(p%tokens(j+1)%text==')'.or.p%tokens(j+1)%text==',')return
            end select
        end do
    end function

    subroutine classify_intentless_vectors(p)
        type(parser_t),intent(inout)::p
        integer::s
        ! The ordinary symbol and procedure argument limits bound this pass.
        ! Each dummy must still have its own verified effect.
        do s=1,p%prog%ns
            if(.not.p%prog%symbols(s)%intentless_vector)cycle
            p%prog%symbols(s)%intentless_effect=prove_intentless_vector(p%prog,s)
            if(p%prog%symbols(s)%intentless_effect==0)then
                if(p%prog%symbols(s)%assumed_size)then
                    if(p%prog%symbols(s)%dimension_line==0)then
                        call fail(p%diag,'Assumed-size dummy without INTENT requires verified read-only use', &
                            p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                    else
                        call fail(p%diag,'Intentless DIMENSION array requires leaf scalar reads or element assignments', &
                            p%prog%symbols(s)%dimension_line,p%prog%symbols(s)%dimension_column)
                    end if
                else if(p%prog%symbols(s)%readonly_explicit_function)then
                    call fail(p%diag,'Explicit-shape function dummy without INTENT requires a verified read-only body', &
                        p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                else if(p%prog%symbols(s)%assumed_shape)then
                    call fail(p%diag,'Omitted INTENT assumed shape requires a verified leaf body and indexed scalar access', &
                        p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                else
                    call fail(p%diag,'Legacy explicit-shape array without INTENT requires verified leaf element access', &
                        p%prog%symbols(s)%line,p%prog%symbols(s)%column)
                end if
                return
            end if
        end do
    end subroutine

    subroutine access_name(p,name)
        type(parser_t),intent(inout)::p
        character(63),intent(out)::name
        character(:),allocatable::op
        if(take(p,'operator')) then
            call expect(p,'(');op=peek(p)
            if(precedence(op)<0) call error(p,'Unsupported defined operator')
            p%p=p%p+1;call expect(p,')');name='operator('//trim(canonical_record_relation(op))//')'
        else
            call read_generic_capable_name(p,name)
        end if
    end subroutine
    subroutine read_generic_capable_name(p,name)
        type(parser_t),intent(inout)::p
        character(63),intent(out)::name
        if(p%diag%code==0.and.p%tokens(p%p)%kind==tk_name.and. &
           (peek(p)=='int'.or.peek(p)=='allocated'.or.peek(p)=='log'.or.peek(p)=='size'.or.peek(p)=='erfc'.or.peek(p)=='select'))then
            name=peek(p)
            p%p=p%p+1
        else
            call read_name(p,name)
        end if
    end subroutine
    integer function find_derived(p,name) result(t)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::name
        integer::j,m,host
        logical::visible
        t=0;host=0
        if(p%scope>0) host=p%prog%procedures(p%scope)%module_id
        if(p%scope<0) host=-p%scope
        do j=1,p%prog%nt
            if(p%prog%derived_types(j)%name/=name) cycle
            m=p%prog%derived_types(j)%module_id
            visible=m==host.and.host>0
            if(.not.visible) visible=p%prog%derived_types(j)%is_public.and.imported(p,m,name)
            if(.not.visible) cycle
            if(t/=0) then
                call error(p,'Ambiguous derived type name: '//name);return
            end if
            t=j
        end do
    end function
    integer function find_component(p,typ,name) result(c)
        type(parser_t),intent(inout)::p
        integer,intent(in)::typ
        character(*),intent(in)::name
        integer::t,j
        c=0;t=typ-ty_derived_base
        if(.not.is_derived_type(typ).or.t>p%prog%nt) then
            call error(p,'Component selection requires a derived type');return
        end if
        do j=1,p%prog%derived_types(t)%ncomponents
            if(p%prog%derived_types(t)%component_names(j)==name) c=j
        end do
        if(c==0) call error(p,'Unknown derived type component: '//name)
    end function
    subroutine derived_definition(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::t,typ,rkind,kexpr,c,line,col,root,charlen,component_rank,lower_root,upper_root,leaf_type
        integer(int64)::lower,upper
        integer(int64),parameter::bound_max=int(huge(0),int64),bound_min=-bound_max-1_int64
        type(value_t)::initial_value
        logical::pub,has_attributes,has_double_colon,component_alloc,component_deferred,component_ptr,component_dim
        character(63)::name
        if(p%prog%nt==max_types) then
            call error(p,'Derived type limit exceeded (16)');return
        end if
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call expect(p,'type');pub=.not.p%prog%module_private(m)
        has_attributes=take(p,',')
        if(has_attributes) then
            if(take(p,'public')) then
                pub=.true.
            else if(take(p,'private')) then
                pub=.false.
            else
                call error(p,'Unsupported derived type attribute');return
            end if
        end if
        has_double_colon=take(p,'::')
        if(has_attributes.and..not.has_double_colon) then
            call error(p,'Derived type attributes require ::');return
        end if
        call read_name(p,name)
        if(find_derived(p,trim(name))/=0) call error(p,'Duplicate derived type')
        if(imported_name(p,name)) call error(p,'Module type conflicts with USE-associated name')
        if(p%diag%code/=0) return
        p%prog%nt=p%prog%nt+1;t=p%prog%nt
        p%prog%derived_types(t)%name=name;p%prog%derived_types(t)%module_id=m
        p%prog%derived_types(t)%is_public=pub
        p%prog%derived_types(t)%line=line;p%prog%derived_types(t)%column=col
        call finish_line(p)
        do while(p%diag%code==0.and.peek(p)/='end'.and.peek(p)/='contains')
            typ=type_name(peek(p))
            if(typ/=ty_integer.and.typ/=ty_real.and.typ/=ty_logical.and.typ/=ty_character.and.peek(p)/='type') then
                call error(p,'Derived components support scalar INTEGER, REAL, LOGICAL or fixed CHARACTER only');return
            end if
            call type_specification(p,typ,rkind,kexpr,component_deferred)
            if(p%diag%code/=0) return
            charlen=-1
            if(typ==ty_character) then
                charlen=rkind;rkind=4
                if(charlen<0.and..not.component_deferred) then
                    call error(p,'Assumed-length CHARACTER components are unsupported');return
                end if
            end if
            component_alloc=.false.;component_ptr=.false.;component_dim=.false.
            if(take(p,','))then
                if(take(p,'dimension'))then
                    call expect(p,'(');call expect(p,':');call expect(p,')')
                    call expect(p,',');call expect(p,'pointer')
                    component_dim=.true.;component_ptr=.true.
                else if(take(p,'pointer'))then
                    component_ptr=.true.
                    if(take(p,','))then
                        call expect(p,'dimension')
                        call expect(p,'(');call expect(p,':');call expect(p,')')
                        component_dim=.true.
                    end if
                else
                    call expect(p,'allocatable');component_alloc=.true.
                end if
            end if
            if(p%diag%code/=0)return
            if(component_ptr)then
                if((typ/=ty_integer.and.typ/=ty_real).or.(rkind/=4.and.rkind/=8))then
                    call error(p,'Declaration-only POINTER components require rank-one INTEGER or REAL kind 4 or 8');return
                end if
            end if
            if(is_derived_type(typ))then
                leaf_type=typ-ty_derived_base
                if(leaf_type>=t)then
                    call error(p,'Derived components require an earlier record type');return
                end if
                if(component_alloc)then
                    if(.not.valid_record_array_element_type(p%prog,leaf_type).and. &
                       .not.valid_mixed_char_record_array_element_type(p%prog,leaf_type).and. &
                       .not.valid_element_owned_array_type(p%prog,leaf_type))then
                        call error(p,'Record-array elements require bounded scalar fields or exactly one allocatable record-array field');return
                    end if
                else if(.not.valid_record_array_leaf_type(p%prog,leaf_type))then
                    call error(p,'Nested scalar components require an earlier plain scalar record type');return
                end if
            end if
            if(component_deferred.and..not.component_alloc)then
                call error(p,'Deferred CHARACTER components require rank-one ALLOCATABLE');return
            end if
            has_double_colon=take(p,'::')
            if((component_alloc.or.component_ptr).and..not.has_double_colon)then
                call error(p,'ALLOCATABLE or POINTER components require ::');return
            end if
            do while(p%diag%code==0)
                line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
                ! Component declarations and percent selectors are
                ! unambiguous identifier contexts. LEN remains the intrinsic
                ! elsewhere; here it can be an ordinary field name.
                call read_construct_name(p,name)
                if(any(p%prog%derived_types(t)%component_names==name)) call error(p,'Duplicate component name')
                c=p%prog%derived_types(t)%ncomponents+1
                if(c>16) then
                    call error(p,'Derived component limit exceeded (16)');return
                end if
                p%prog%derived_types(t)%ncomponents=c
                p%prog%derived_types(t)%component_names(c)=name
                p%prog%derived_types(t)%component_types(c)=typ
                p%prog%derived_types(t)%component_kinds(c)=rkind
                p%prog%derived_types(t)%component_lengths(c)=charlen
                p%prog%derived_types(t)%component_deferred_character(c)=component_deferred
                if(typ==ty_character) p%prog%derived_types(t)%component_length_exprs(c)=kexpr
                p%prog%derived_types(t)%component_lines(c)=line;p%prog%derived_types(t)%component_columns(c)=col
                component_rank=0
                if(component_ptr)then
                    component_rank=1
                    if(.not.component_dim)then
                        call expect(p,'(');call expect(p,':');call expect(p,')')
                    end if
                    if(p%diag%code/=0)return
                    if(peek(p)=='='.or.peek(p)=='=>'.or.peek(p)=='(')then
                        call error(p,'Declaration-only POINTER components require bare deferred bounds and no initializer');return
                    end if
                else if(component_alloc)then
                    call expect(p,'(')
                    do
                        component_rank=component_rank+1
                        if(is_derived_type(typ).and.component_rank>1)then
                            call error(p,'Allocatable plain-record components support rank one only');return
                        end if
                        if(component_rank>2.or.(typ==ty_character.and.component_rank>1))then
                            call error(p,'Allocatable components support numeric/logical rank one/two and CHARACTER rank one');return
                        end if
                        call expect(p,':')
                        if(.not.take(p,','))exit
                    end do
                    call expect(p,')')
                    if(p%diag%code/=0)return
                else if(take(p,'('))then
                    if(is_derived_type(typ))then
                        call error(p,'Nonallocatable derived components must be scalar');return
                    end if
                    if(typ/=ty_integer.and.typ/=ty_real)then
                        call error(p,'Fixed array components support rank-one INTEGER and REAL only');return
                    end if
                    component_rank=1
                    lower=1_int64;lower_root=0
                    upper_root=constant_component_bound(p,upper)
                    if(p%diag%code/=0)return
                    if(take(p,':'))then
                        lower=upper;lower_root=upper_root
                        upper_root=constant_component_bound(p,upper)
                        if(p%diag%code/=0)return
                    end if
                    if(peek(p)==',')then
                        call error(p,'Fixed array components support rank one only');return
                    end if
                    call expect(p,')')
                    if(p%diag%code/=0)return
                    if(lower<bound_min.or.lower>bound_max.or.upper<bound_min.or.upper>bound_max)then
                        call error(p,'Fixed component bounds exceed default INTEGER range');return
                    end if
                    if(upper-lower+1_int64>max_array_elements)then
                        call error(p,'Fixed component extent exceeds interpreter array element limit');return
                    end if
                    p%prog%derived_types(t)%component_lower(c)=lower
                    p%prog%derived_types(t)%component_upper(c)=upper
                    p%prog%derived_types(t)%component_lower_expr(c)=lower_root
                    p%prog%derived_types(t)%component_upper_expr(c)=upper_root
                end if
                p%prog%derived_types(t)%component_ranks(c)=component_rank
                p%prog%derived_types(t)%component_allocatable(c)=component_alloc
                p%prog%derived_types(t)%component_pointer(c)=component_ptr
                if(take(p,'=')) then
                    if(component_alloc)then
                        call error(p,'Allocatable component default initialization is unsupported');return
                    end if
                    if(is_derived_type(typ))then
                        call error(p,'Nested scalar record components inherit their leaf defaults; explicit initialization is unsupported');return
                    end if
                    if(.not.has_double_colon) then
                        call error(p,'Component initialization requires ::');return
                    end if
                    root=expression(p,0)
                    if(p%diag%code/=0) return
                    if(.not.valid_component_initializer(p%prog,root,p%scope,0)) then
                        call error(p,'Component defaults require supported scalar constant expressions');return
                    end if
                    call assignment_types(p,typ,p%prog%expressions(root)%typ)
                    if(p%diag%code/=0) return
                    call evaluate_constant(p%prog,root,initial_value,p%diag,typ,rkind)
                    if(p%diag%code/=0) then
                        p%diag%code=1;p%diag%message='Invalid component default: '//p%diag%message;return
                    end if
                    p%prog%derived_types(t)%component_initializers(c)=root
                end if
                if(.not.take(p,',')) exit
            end do
            call finish_line(p)
        end do
        if(take(p,'contains')) then
            call finish_line(p)
            call type_bindings(p,t)
        end if
        p%prog%derived_types(t)%end_line=p%tokens(p%p)%line
        p%prog%derived_types(t)%end_column=p%tokens(p%p)%column
        call expect(p,'end');call expect(p,'type')
        if(p%tokens(p%p)%kind==tk_name) then
            if(peek(p)/=p%prog%derived_types(t)%name) call error(p,'END TYPE name does not match')
            p%p=p%p+1
        end if
        if(p%prog%derived_types(t)%ncomponents==0) call error(p,'Empty derived types are unsupported')
        call finish_line(p)
    end subroutine
    subroutine generic_interface(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::g,j,n,line,col,origins(max_modules),norigins,ios
        type(generic_t),allocatable::grown(:)
        character(63)::name,specific
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call expect(p,'interface');call read_generic_capable_name(p,name);call finish_line(p)
        if(imported_name(p,name))then
            call generic_extension_origins(p%prog,m,name,origins,norigins)
            if(norigins<=0)call error(p,'Module generic conflicts with USE-associated name')
        end if
        if(p%diag%code/=0) return
        do j=1,p%prog%ng
            if(p%prog%generics(j)%module_id==m.and.p%prog%generics(j)%name==name) &
                call error(p,'Duplicate named generic interface')
        end do
        if(p%prog%ng==max_generics) then
            call error(p,'Generic interface limit exceeded');return
        end if
        if(p%prog%ng==size(p%prog%generics)) then
            allocate(grown(min(max_generics,2*size(p%prog%generics))),stat=ios)
            if(ios/=0) then
                call error(p,'Unable to grow generic interface storage');return
            end if
            grown(1:p%prog%ng)=p%prog%generics(1:p%prog%ng)
            call move_alloc(grown,p%prog%generics)
        end if
        p%prog%ng=p%prog%ng+1;g=p%prog%ng
        p%prog%generics(g)%name=name;p%prog%generics(g)%module_id=m
        p%prog%generics(g)%line=line;p%prog%generics(g)%column=col
        do while(peek(p)=='module'.and.p%diag%code==0)
            call expect(p,'module');call expect(p,'procedure')
            if(peek(p)=='::') p%p=p%p+1
            do while(p%diag%code==0)
                call read_name(p,specific);n=p%prog%generics(g)%nprocedures+1
                if(n>max_named_generic_specifics) then
                    call error(p,'Named generic specific procedure limit exceeded (32)');return
                end if
                if(any(p%prog%generics(g)%procedure_names==specific)) call error(p,'Duplicate generic specific')
                p%prog%generics(g)%nprocedures=n;p%prog%generics(g)%procedure_names(n)=specific
                if(.not.take(p,',')) exit
            end do
            call finish_line(p)
        end do
        if(p%prog%generics(g)%nprocedures==0) call error(p,'Generic interface has no procedures')
        call expect(p,'end');call expect(p,'interface')
        if(p%tokens(p%p)%kind==tk_name) then
            if(peek(p)/=name) call error(p,'END INTERFACE name does not match')
            p%p=p%p+1
        end if
        call finish_line(p)
    end subroutine
    subroutine resolve_generics(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::g,j,k,f,other,a,b,n,prefix,x,y,parent,nlocal,total,norigins,origins(max_modules)
        logical::overlap
        if(p%diag%code/=0) return
        do g=1,p%prog%ng
            if(p%prog%generics(g)%module_id/=m) cycle
            do j=1,p%prog%ns
                if(p%prog%symbols(j)%scope/=-m) cycle
                if(p%prog%symbols(j)%name==p%prog%generics(g)%name) &
                    call error(p,'Generic name conflicts with module data')
            end do
            do j=1,p%prog%nt
                if(p%prog%derived_types(j)%module_id/=m) cycle
                if(p%prog%derived_types(j)%name==p%prog%generics(g)%name) &
                    call error(p,'Generic constructor overrides are unsupported')
            end do
            do j=1,p%prog%np
                if(p%prog%procedures(j)%module_id/=m.or.p%prog%procedures(j)%parent_procedure/=0) cycle
                if(p%prog%procedures(j)%name==p%prog%generics(g)%name) &
                    call error(p,'A generic sharing its specific procedure name is unsupported')
            end do
            do j=1,p%prog%generics(g)%nprocedures
                f=0
                do k=1,p%prog%np
                    if(p%prog%procedures(k)%module_id/=m.or.p%prog%procedures(k)%parent_procedure/=0) cycle
                    if(p%prog%procedures(k)%name==p%prog%generics(g)%procedure_names(j)) f=k
                end do
                if(f==0) then
                    call error(p,'Generic specific procedure is absent');return
                end if
                select case(trim(p%prog%generics(g)%name))
                case('allocated','log','size')
                    ! Their supported user signatures are disjoint from the
                    ! ordinary intrinsic lanes: one required scalar record.
                    if(p%prog%procedures(f)%is_subroutine.or.size(p%prog%procedures(f)%args)/=1)then
                        call error(p,'ALLOCATED, LOG and SIZE extensions require one scalar derived dummy');return
                    end if
                    a=p%prog%procedures(f)%args(1)
                    associate(v=>p%prog%symbols(a))
                    if(.not.is_derived_type(v%typ).or.v%rank/=0.or.v%is_optional.or.v%dummy_intent/=1.or. &
                       v%is_allocatable.or.v%is_pointer.or.v%is_class)then
                        call error(p,'ALLOCATED, LOG and SIZE extensions require one scalar derived dummy');return
                    end if
                    end associate
                end select
                p%prog%generics(g)%procedures(j)=f
                do k=1,j-1
                    other=p%prog%generics(g)%procedures(k)
                    if(p%prog%procedures(f)%is_subroutine.neqv.p%prog%procedures(other)%is_subroutine) then
                        call error(p,'Generic interface cannot mix functions and subroutines');return
                    end if
                    n=size(p%prog%procedures(f)%args)
                    if(n/=size(p%prog%procedures(other)%args)) cycle
                    ! All dummies are required. Check every positional prefix,
                    ! including fully keyword calls, for intersecting signatures.
                    do prefix=0,n
                        overlap=.true.
                        do x=1,n
                            a=p%prog%procedures(f)%args(x);y=x
                            if(x>prefix) then
                                do y=prefix+1,n
                                    b=p%prog%procedures(other)%args(y)
                                    if(p%prog%symbols(a)%name==p%prog%symbols(b)%name) exit
                                end do
                            end if
                            if(y>n) then
                                overlap=.false.;exit
                            end if
                            b=p%prog%procedures(other)%args(y)
                            if(p%prog%symbols(a)%typ/=p%prog%symbols(b)%typ.or. &
                               p%prog%symbols(a)%real_kind/=p%prog%symbols(b)%real_kind.or. &
                               p%prog%symbols(a)%rank/=p%prog%symbols(b)%rank) then
                                overlap=.false.;exit
                            end if
                        end do
                        if(overlap) then
                            call error(p,'Ambiguous generic specific procedures');return
                        end if
                    end do
                end do
            end do
            call generic_extension_origins(p%prog,m,p%prog%generics(g)%name,origins,norigins)
            if(norigins<0)then
                call error(p,'Module generic conflicts with USE-associated name');return
            end if
            if(norigins>0)then
                nlocal=p%prog%generics(g)%nprocedures
                total=nlocal
                do j=1,norigins
                    parent=origins(j)
                    n=p%prog%generics(parent)%nprocedures
                    if(n>size(p%prog%generics(g)%procedures)-total)then
                        call error(p,'Merged named generic specific procedure limit exceeded (32)');return
                    end if
                    p%prog%generics(g)%procedures(total+1:total+n)=p%prog%generics(parent)%procedures(:n)
                    p%prog%generics(g)%procedure_names(total+1:total+n)=p%prog%generics(parent)%procedure_names(:n)
                    total=total+n
                end do
                p%prog%generics(g)%nprocedures=total
                if(.not.valid_merged_generic_origins(p%prog,g,nlocal,origins(:norigins)))then
                    call error(p,'Merged generic needs distinguishable ordinary specifics of one procedure category');return
                end if
            end if
        end do
    end subroutine
    integer function find_generic(p,name) result(g)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::name
        integer::j,m,host,local,origins(max_modules),norigins
        integer::alias
        g=0;host=0;local=0;origins=0;norigins=0
        if(p%scope>0)then
            g=standalone_local_generic(p%prog,p%scope,name)
            if(g<0)then
                call error(p,'Ambiguous or conflicting procedure USE-associated generic: '//name)
                g=0
                return
            end if
            if(g>0.or.in_standalone_external(p))return
            if(standalone_local_procedure(p%prog,p%scope,name)/=0)return
        end if
        if(p%scope>0)then
            host=p%prog%procedures(p%scope)%parent_procedure
            if(host>0)then
                if(standalone_external_procedure(p%prog%procedures(host)))then
                    g=host_external_named_generic(p%prog,p%scope,name)
                    return
                end if
            end if
            host=0
        end if
        alias=use_generic_alias(p%prog,p%scope,name)
        if(alias<0)then
            call error(p,'Conflicting USE ONLY generic alias: '//trim(name));return
        end if
        if(p%scope>0) host=p%prog%procedures(p%scope)%module_id
        if(p%scope<0) host=-p%scope
        if(host>0)then
            do j=1,p%prog%ng
                if(p%prog%generics(j)%name/=name.or.p%prog%generics(j)%module_id/=host)cycle
                if(local/=0)then
                    call error(p,'Duplicate local named generic interface');return
                end if
                local=j
            end do
            if(local>0)then
                call generic_extension_origins(p%prog,host,name,origins,norigins)
                if(norigins<0)then
                    call error(p,'Module generic conflicts with USE-associated name');return
                end if
                g=local
            end if
        end if
        do j=1,p%prog%ng
            if(p%prog%generics(j)%name/=name) cycle
            m=p%prog%generics(j)%module_id
            if(m==host.or..not.p%prog%generics(j)%is_public)cycle
            if(.not.imported(p,m,name))cycle
            if(local>0)then
                if(any(origins(:norigins)==j))cycle
            end if
            if(g/=0) then
                call error(p,'Combining same-name generics from different modules is unsupported');return
            end if
            g=j
        end do
        if(alias>0)then
            if(g/=0)then
                call error(p,'Conflicting USE ONLY generic alias: '//trim(name));return
            end if
            g=alias
        end if
    end function
    subroutine select_generic(p,e,actuals,keywords)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        integer,intent(in)::actuals(:)
        character(63),intent(in)::keywords(:)
        integer::j,k,f,n,nf,a,d,slot,selected,score,best,slots(max_procedure_arguments),selected_slots(max_procedure_arguments)
        logical::match
        n=size(actuals);selected=0;best=-1;selected_slots=0
        if(e%generic_id<1.or.e%generic_id>p%prog%ng) then
            call error(p,'Invalid generic interface binding');return
        end if
        do j=1,p%prog%generics(e%generic_id)%nprocedures
            f=p%prog%generics(e%generic_id)%procedures(j)
            ! Module specification parsing precedes resolve_generics. A call
            ! here has only specific names, not safe procedure indices yet.
            if(f<1.or.f>p%prog%np) then
                if(can_defer_compound_bound_call(p,e,actuals,keywords))then
                    e%kind=ex_user_call;e%typ=ty_integer;e%real_kind=4
                    return ! producer-only placeholder; the module closes every root
                end if
                call error(p,'Unresolved generic specific binding: generic specification calls are unsupported');return
            end if
            if(.not.allocated(p%prog%procedures(f)%args)) then
                call error(p,'Unresolved generic specific dummy arguments');return
            end if
            nf=size(p%prog%procedures(f)%args)
            if(n>nf) cycle
            slots=0;match=.true.;score=1
            do k=1,n
                slot=k
                if(keywords(k)/='') then
                    do slot=1,nf
                        d=p%prog%procedures(f)%args(slot)
                        if(generic_dummy_keyword(p%prog,e%generic_id,f,slot)==keywords(k)) exit
                    end do
                end if
                if(slot>nf) then
                    match=.false.;exit
                end if
                if(slots(slot)/=0) then
                    match=.false.;exit
                end if
                slots(slot)=actuals(k);a=actuals(k);d=p%prog%procedures(f)%args(slot)
                if(p%prog%expressions(a)%typ/=p%prog%symbols(d)%typ) match=.false.
                if(numeric(p%prog%symbols(d)%typ)) then
                    if(p%prog%expressions(a)%real_kind/=p%prog%symbols(d)%real_kind) match=.false.
                end if
                if(p%prog%expressions(a)%rank/=p%prog%symbols(d)%rank) then
                    if(p%prog%procedures(f)%is_elemental) then
                        score=0
                    else
                        match=.false.
                    end if
                end if
            end do
            do k=1,nf
                if(slots(k)==0.and..not.p%prog%symbols(p%prog%procedures(f)%args(k))%is_optional) match=.false.
            end do
            if(.not.match.or.score<best) cycle
            if(score==best) then
                call error(p,'Ambiguous generic procedure call');return
            end if
            selected=f;best=score;selected_slots=slots
        end do
        if(selected==0) then
            ! A function generic may extend one of the supported intrinsics. User specifics
            ! retain priority; only an unmatched function reference can fall
            ! back, and ordinary intrinsic association/type checks still run.
            if(e%kind==ex_call.and.(e%op=='repeat'.or.e%op=='int'.or.e%op=='max'.or. &
                e%op=='minval'.or.e%op=='maxval'.or.e%op=='allocated'.or.e%op=='log'.or.e%op=='size')) then
                ! Additional intrinsic fallback supports positional syntax only.
                ! Existing REPEAT fallback retains its named-argument contract.
                match=e%op=='repeat'.or.e%op=='allocated'.or.e%op=='log'.or.e%op=='size'.or.all(keywords=='')
                if(e%op/='repeat'.and.n>16)match=.false.
                if((e%op=='allocated'.or.e%op=='log').and.n/=1)match=.false.
                if(e%op=='size'.and.(n<1.or.n>2))match=.false.
                do j=1,p%prog%generics(e%generic_id)%nprocedures
                    f=p%prog%generics(e%generic_id)%procedures(j)
                    if(p%prog%procedures(f)%is_subroutine) match=.false.
                end do
                if(match) then
                    e%generic_id=0;e%symbol=0;e%args=actuals
                    return
                end if
            end if
            call error(p,'No matching specific procedure for generic '//trim(p%prog%generics(e%generic_id)%name));return
        end if
        e%symbol=selected;e%args=selected_slots(:size(p%prog%procedures(selected)%args))
    end subroutine
    logical function readonly_size_bound_actual(p,root,owner,scope,member) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::root,owner,scope
        logical,intent(in)::member
        integer::d,t,n
        ok=.false.
        if(root<1.or.root>p%prog%ne.or.owner<1.or.owner>p%prog%ns)return
        associate(x=>p%prog%expressions(root),v=>p%prog%symbols(owner))
        if(x%kind/=ex_variable.or.x%rank/=1.or.x%extent/=-1_int64.or.x%scope/=scope.or. &
           x%lexical_block/=0.or.x%parenthesized)return
        if(v%typ/=ty_integer)then
            if(v%typ==ty_logical)then
                if(.not.logical_size_result_role(p,owner,scope,member).or.x%typ==ty_character)return
            else
                if(.not.v%is_dummy.or.v%dummy_intent/=2.or..not.v%is_target.or.x%typ/=ty_character.or. &
                   .not.valid_compound_owning_vector_type(p%prog,v%typ-ty_derived_base))return
                if(member)then
                    if(.not.valid_pending_compound_series_out(p%prog,owner))return
                else if(.not.p%prog%procedures(scope)%is_subroutine)then
                    return
                end if
            end if
        end if
        d=x%symbol;t=x%typ-ty_derived_base
        if(d<1.or.d>=owner)return
        if(x%typ==ty_character)then
            associate(v=>p%prog%symbols(d))
            if(v%scope/=scope.or.v%rank/=1.or.v%typ/=ty_character.or.v%real_kind/=4.or. &
               x%real_kind/=4.or.x%character_len/=-1.or.v%character_len/=-1.or.v%length_expr/=0.or. &
               .not.v%is_dummy.or.v%dummy_intent/=1.or..not.v%assumed_shape.or. &
               v%is_optional.or.v%assumed_size.or.v%is_allocatable.or.v%is_pointer.or.v%is_target.or. &
               v%is_class.or.v%deferred_character.or.v%lexical_block/=0.or.v%lower_expr/=0.or. &
               v%lower_bound/=1_int64.or.v%upper_bound/=0_int64)return
            end associate
            if(member)then
                associate(f=>p%prog%procedures(scope))
                if(.not.allocated(f%args))return
                if(lbound(f%args,1)/=1.or.size(f%args)>max_procedure_arguments)return
                if(count(f%args==d)/=1)return
                end associate
            end if
            ok=.true.;return
        end if
        if(.not.valid_record_array_leaf_type(p%prog,t).or..not.record_array_element_layout(p%prog,t,n))return
        if(.not.valid_assumed_shape_record_dummy(p%prog,d,require_membership=member))return
        associate(owner_dummy=>p%prog%symbols(d))
        ok=owner_dummy%scope==scope.and.owner_dummy%typ==x%typ.and.owner_dummy%rank==1.and. &
           owner_dummy%dummy_intent==1.and..not.owner_dummy%is_optional.and..not.owner_dummy%is_target.and. &
           .not.owner_dummy%assumed_size
        end associate
        end associate
    end function

    logical function logical_size_result_role(p,owner,scope,member) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::owner,scope
        logical,intent(in)::member
        ok=.false.
        if(scope<1.or.scope>p%prog%np.or.owner<1.or.owner>p%prog%ns)return
        associate(f=>p%prog%procedures(scope),v=>p%prog%symbols(owner))
        if(f%module_id<1.or.f%is_subroutine.or..not.f%is_pure.or.f%is_elemental.or.f%is_recursive.or. &
           f%parent_procedure/=0.or.f%main_host)return
        if(v%typ/=ty_logical.or.v%real_kind/=4.or.v%scope/=scope.or.v%lexical_block/=0.or. &
           v%is_dummy.or.v%is_pointer.or.v%is_parameter.or.v%is_target.or.v%is_allocatable.or.v%is_saved)return
        if(member)then
            if(f%result_symbol/=owner.or.v%rank/=1.or..not.v%is_automatic.or.v%lower_expr/=0.or.v%lower_bound/=1)return
        else
            if(p%pending_flat_result_shape/=owner)return
        end if
        ok=.true.
        end associate
    end function

    logical function can_defer_compound_bound_call(p,e,actuals,keywords) result(ok)
        type(parser_t),intent(in)::p
        type(expr_t),intent(in)::e
        integer,intent(in)::actuals(:)
        character(63),intent(in)::keywords(:)
        integer::g,a,t,s,owner,proc,start
        ok=.false.
        owner=p%bound_declaration_symbol;proc=p%scope;g=e%generic_id
        if(owner<1.or.owner>p%prog%ns.or.proc<1.or.proc>p%prog%np.or.p%lexical_block/=0)return
        if(g<1.or.g>p%prog%ng.or.e%kind/=ex_call.or.size(actuals)/=1.or.size(keywords)/=1)return
        if(keywords(1)/='')return
        start=p%compound_bound_start
        if(start<1.or.start>=p%p)return
        if(e%line/=p%tokens(start)%line.or.e%column/=p%tokens(start)%column)return
        if(p%prog%generics(g)%module_id<1.or.p%prog%generics(g)%module_id/=p%prog%procedures(proc)%module_id)return
        associate(v=>p%prog%symbols(owner))
        if(v%real_kind/=4.or.v%scope/=proc.or.v%is_allocatable.or. &
           v%is_parameter.or.v%is_saved.or.v%is_pointer)return
        end associate
        a=actuals(1)
        if(a<1.or.a>p%prog%ne)return
        if(p%prog%symbols(owner)%is_dummy.or.p%prog%symbols(owner)%is_target)then
            if(.not.p%prog%symbols(owner)%is_dummy.or..not.p%prog%symbols(owner)%is_target)return
            if(p%prog%symbols(owner)%typ<ty_derived_base)return
        end if
        if(e%op=='size'.and.readonly_size_bound_actual(p,a,owner,proc,.false.))then
            ok=.true.;return
        end if
        if(p%prog%symbols(owner)%is_dummy.or.p%prog%symbols(owner)%is_target)return
        if(p%prog%symbols(owner)%typ/=ty_integer)then
            if(p%prog%symbols(owner)%typ==ty_logical.or.p%pending_flat_result_shape/=owner)return
        end if
        associate(x=>p%prog%expressions(a))
        if(x%kind/=ex_variable.or.x%scope/=proc.or.x%lexical_block/=0.or.x%rank/=0.or.x%parenthesized)return
        s=x%symbol;t=x%typ
        end associate
        if(s<1.or.s>=owner)return
        if(.not.valid_compound_owning_vector_type(p%prog,t-ty_derived_base))return
        associate(v=>p%prog%symbols(s))
        ok=v%is_dummy.and.v%dummy_intent==1.and.v%typ==t.and.v%scope==proc.and.v%rank==0.and. &
           .not.(v%is_optional.or.v%is_allocatable.or.v%is_pointer.or.v%is_target.or.v%is_class)
        end associate
    end function

    logical function pending_flat_result_bound(p,s) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::s
        integer::j,f,root
        ok=.false.
        if(s<1.or.s>p%prog%ns)return
        associate(v=>p%prog%symbols(s))
        f=v%scope;root=v%upper_expr
        if(f<1.or.f>p%prog%np.or.root<1.or.root>p%prog%ne)return
        if(v%rank/=1.or.v%lower_expr/=0.or.v%lower_bound/=1.or.v%upper_bound/=0.or..not.v%is_automatic.or. &
           v%is_saved.or.v%is_allocatable.or.v%is_dummy.or.v%is_pointer.or.v%is_target.or.v%is_class.or. &
           .not.valid_record_array_leaf_type(p%prog,v%typ-ty_derived_base))return
        end associate
        if(.not.p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_subroutine.or. &
           p%prog%procedures(f)%is_elemental.or.p%prog%procedures(f)%is_recursive)return
        do j=1,p%n_forward_compound_bounds
            if(p%forward_compound_owner(j)/=s.or.p%forward_compound_root(j)/=root)cycle
            associate(e=>p%prog%expressions(root))
            ok=e%kind==ex_user_call.and.e%symbol==0.and.e%scope==f
            end associate
            return
        end do
    end function

    subroutine bind_forward_compound_bounds(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        type(expr_t)::e
        integer::j,root,owner,f,saved_scope
        logical::size_fallback
        if(p%diag%code/=0)return
        saved_scope=p%scope
        do j=1,p%n_forward_compound_bounds
            root=p%forward_compound_root(j);owner=p%forward_compound_owner(j)
            if(root==0)cycle
            if(root<1.or.root>p%prog%ne.or.owner<1.or.owner>p%prog%ns)then
                call error(p,'Invalid deferred compound bound occurrence');return
            end if
            e=p%prog%expressions(root);f=e%scope
            if(f<1.or.f>p%prog%np)then
                call fail(p%diag,'Invalid deferred compound bound scope',e%line,e%column);return
            end if
            if(p%prog%procedures(f)%module_id/=m)then
                call fail(p%diag,'Deferred compound bound escaped its defining module',e%line,e%column);return
            end if
            if(p%prog%symbols(owner)%rank/=1.or.p%prog%symbols(owner)%upper_expr/=root.or. &
               p%prog%symbols(owner)%lower_expr/=0.or.p%prog%symbols(owner)%scope/=f)then
                call fail(p%diag,'Deferred generic must be the complete rank-one local INTEGER upper bound',e%line,e%column)
                return
            end if
            p%scope=f
            size_fallback=e%op=='size'.and.readonly_size_bound_actual(p,e%args(1),owner,f,.true.)
            if(size_fallback)e%kind=ex_call
            call select_generic(p,e,p%prog%expressions(root)%args,[character(63)::''])
            if(p%diag%code/=0)return
            if(size_fallback)then
                if(e%symbol/=0.or.e%generic_id/=0)then
                    call fail(p%diag,'Matching named SIZE specific in this automatic bound is unsupported',e%line,e%column);return
                end if
                call call_type(p,e,'size')
                if(p%diag%code/=0)return
                p%prog%expressions(root)=e
                if(p%prog%symbols(owner)%is_dummy)then
                    if(.not.valid_compound_series_out(p%prog,owner))then
                        call fail(p%diag,'Deferred intrinsic SIZE requires the exact CHARACTER-bound compound TARGET OUT',e%line,e%column)
                        return
                    end if
                else if(.not.valid_automatic_bound(p%prog,root,f))then
                    call fail(p%diag,'Deferred intrinsic SIZE requires a required readonly supported vector dummy',e%line,e%column);return
                end if
                p%forward_compound_root(j)=0;p%forward_compound_owner(j)=0
                cycle
            end if
            if(e%symbol==0)then
                call fail(p%diag,'Unresolved deferred compound specification call',e%line,e%column);return
            end if
            e%op=''
            p%prog%expressions(root)=e
            if(.not.valid_compound_integer_generic_call(p%prog,root,require_bound=.true.))then
                call fail(p%diag,'Deferred generic bound needs an unambiguous PURE readonly scalar record function',e%line,e%column)
                return
            end if
            p%forward_compound_root(j)=0;p%forward_compound_owner(j)=0
        end do
        p%n_forward_compound_bounds=0;p%scope=saved_scope
    end subroutine

    subroutine type_bindings(p,t)
        type(parser_t),intent(inout)::p
        integer,intent(in)::t
        integer::b,lin,col
        logical::pub
        character(16)::binding_limit_text
        character(63)::name,target
        character(:),allocatable::op
        do while(p%diag%code==0.and.peek(p)/='end')
            lin=p%tokens(p%p)%line;col=p%tokens(p%p)%column
            if(take(p,'procedure')) then
                pub=.true.
                if(take(p,',')) then
                    if(take(p,'private')) then
                        pub=.false.
                    else if(.not.take(p,'public')) then
                        call error(p,'Type bindings support default PASS and PUBLIC/PRIVATE only');return
                    end if
                end if
                call expect(p,'::')
                do
                call read_name(p,name);target=name
                if(take(p,'=>')) call read_name(p,target)
                if(any(p%prog%derived_types(t)%binding_names==name).or. &
                   any(p%prog%derived_types(t)%component_names==name)) call error(p,'Duplicate type member name')
                b=p%prog%derived_types(t)%nbindings+1
                if(b>max_type_bindings) then
                    write(binding_limit_text,'(i0)')max_type_bindings
                    call error(p,'Type binding limit exceeded ('//trim(binding_limit_text)//')');return
                end if
                p%prog%derived_types(t)%nbindings=b
                p%prog%derived_types(t)%binding_names(b)=name;p%prog%derived_types(t)%binding_targets(b)=target
                p%prog%derived_types(t)%binding_public(b)=pub
                p%prog%derived_types(t)%binding_lines(b)=lin;p%prog%derived_types(t)%binding_columns(b)=col
                if(p%diag%code/=0)return
                if(.not.take(p,','))exit
                end do
            else if(take(p,'generic')) then
                pub=.true.
                if(take(p,','))then
                    if(take(p,'private'))then
                        pub=.false.
                    else
                        call expect(p,'public')
                    end if
                end if
                call expect(p,'::')
                if(take(p,'operator'))then
                    call expect(p,'(');op=canonical_record_relation(peek(p))
                    if(.not.type_operator_symbol(op))then
                        call error(p,'Unsupported type-bound operator symbol');return
                    end if
                    p%p=p%p+1;call expect(p,')');call expect(p,'=>');call read_name(p,name)
                    if(p%diag%code/=0)return
                    associate(typ=>p%prog%derived_types(t))
                    b=typ%noperators+1
                    if(b>max_type_operators)then
                        call error(p,'Type-bound operator specific limit exceeded');return
                    end if
                    typ%noperators=b
                    typ%operators(b)%op=op;typ%operators(b)%binding=name
                    typ%operators(b)%is_public=pub
                    typ%operators(b)%line=lin;typ%operators(b)%column=col
                    end associate
                else
                    if(.not.pub)then
                        call error(p,'Private formatted WRITE generic is unsupported');return
                    end if
                    call expect(p,'write');call expect(p,'(')
                    call expect(p,'formatted');call expect(p,')');call expect(p,'=>');call read_name(p,name)
                    if(len_trim(p%prog%derived_types(t)%write_binding)>0) call error(p,'Duplicate formatted WRITE binding')
                    p%prog%derived_types(t)%write_binding=name
                    p%prog%derived_types(t)%write_line=lin;p%prog%derived_types(t)%write_column=col
                end if
            else
                call error(p,'Unsupported type-bound declaration');return
            end if
            call finish_line(p)
        end do
    end subroutine
    subroutine resolve_bindings(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::t,b,f,j,a,o,k,g,d,q
        integer::expected(6),intents(6)
        do t=1,p%prog%nt
            if(p%prog%derived_types(t)%module_id/=m) cycle
            do b=1,p%prog%derived_types(t)%nbindings
                f=0
                do j=1,p%prog%np
                    if(p%prog%procedures(j)%module_id/=m.or.p%prog%procedures(j)%parent_procedure/=0) cycle
                    if(p%prog%procedures(j)%name==p%prog%derived_types(t)%binding_targets(b)) f=j
                end do
                if(f==0) then
                    call error(p,'Type binding implementation must be a same-module procedure');return
                end if
                if(size(p%prog%procedures(f)%args)<1.or.p%prog%procedures(f)%is_elemental) then
                    call error(p,'Type binding requires a scalar passed-object dummy and is not ELEMENTAL');return
                end if
                a=p%prog%procedures(f)%args(1)
                if(p%prog%symbols(a)%typ/=ty_derived_base+t.or..not.p%prog%symbols(a)%is_class.or. &
                   p%prog%symbols(a)%rank/=0) then
                    call error(p,'First binding dummy must be CLASS of its declared type');return
                end if
                p%prog%derived_types(t)%binding_procedures(b)=f
                if(p%prog%derived_types(t)%write_binding==p%prog%derived_types(t)%binding_names(b)) then
                    p%prog%derived_types(t)%write_procedure=f
                    if(.not.p%prog%procedures(f)%is_subroutine.or.size(p%prog%procedures(f)%args)/=6) then
                        call error(p,'Defined formatted WRITE requires six subroutine dummies');return
                    end if
                    expected=[ty_derived_base+t,ty_integer,ty_character,ty_integer,ty_integer,ty_character]
                    intents=[1,1,1,1,2,3]
                    do j=1,6
                        a=p%prog%procedures(f)%args(j)
                        if(p%prog%symbols(a)%typ/=expected(j).or.p%prog%symbols(a)%dummy_intent/=intents(j)) &
                            call error(p,'Defined formatted WRITE dummy types or intents differ')
                        if(j==4) then
                            if(p%prog%symbols(a)%rank/=1.or..not.p%prog%symbols(a)%assumed_shape) &
                                call error(p,'Defined formatted WRITE V_LIST must be an assumed-shape vector')
                        else if(p%prog%symbols(a)%rank/=0) then
                            call error(p,'Defined formatted WRITE dummies must be scalar except V_LIST')
                        end if
                        if(expected(j)==ty_integer.and.p%prog%symbols(a)%real_kind/=4) &
                            call error(p,'Defined formatted WRITE requires default INTEGER dummies')
                        if(expected(j)==ty_character.and.p%prog%symbols(a)%character_len/=-1) &
                            call error(p,'Defined formatted WRITE requires assumed-length CHARACTER dummies')
                    end do
                end if
            end do
            if(len_trim(p%prog%derived_types(t)%write_binding)>0.and.p%prog%derived_types(t)%write_procedure==0) &
                call error(p,'Defined WRITE generic refers to an unknown binding')
            associate(typ=>p%prog%derived_types(t))
            do o=1,typ%noperators
                f=0
                do b=1,typ%nbindings
                    if(typ%binding_names(b)==typ%operators(o)%binding) f=typ%binding_procedures(b)
                end do
                if(.not.valid_type_operator_specific(p%prog,t,o,f))then
                    call fail(p%diag,'Type-bound operator requires a scalar two-input function and default CLASS PASS object', &
                        typ%operators(o)%line,typ%operators(o)%column)
                    return
                end if
                do k=1,o-1
                    if(typ%operators(k)%op/=typ%operators(o)%op)cycle
                    g=typ%operators(k)%procedure
                    d=p%prog%procedures(g)%args(2);q=p%prog%procedures(f)%args(2)
                    if(typ%operators(k)%is_public.neqv.typ%operators(o)%is_public)then
                        call error(p,'Inconsistent visibility of type-bound operator specifics');return
                    end if
                    if(p%prog%symbols(d)%typ==p%prog%symbols(q)%typ.and. &
                       p%prog%symbols(d)%real_kind==p%prog%symbols(q)%real_kind)then
                        call error(p,'Ambiguous type-bound operator specifics');return
                    end if
                end do
                typ%operators(o)%procedure=f
            end do
            end associate
        end do
    end subroutine
    integer function find_binding(p,typ,name) result(b)
        type(parser_t),intent(inout)::p
        integer,intent(in)::typ
        character(*),intent(in)::name
        integer::t,j,host
        b=0;t=typ-ty_derived_base
        if(.not.is_derived_type(typ).or.t>p%prog%nt) then
            call error(p,'Type-bound call requires a derived object');return
        end if
        host=0
        if(p%scope>0) host=p%prog%procedures(p%scope)%module_id
        do j=1,p%prog%derived_types(t)%nbindings
            if(p%prog%derived_types(t)%binding_names(j)/=name) cycle
            if(.not.p%prog%derived_types(t)%binding_public(j).and.host/=p%prog%derived_types(t)%module_id) then
                call error(p,'Inaccessible private type binding');return
            end if
            b=j
        end do
        if(b==0) call error(p,'Unknown type binding: '//name)
    end function
    subroutine operator_interface(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::o,j,n,line,col
        character(:),allocatable::op
        character(63)::name
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        call expect(p,'interface');call expect(p,'operator');call expect(p,'(')
        op=trim(canonical_record_relation(peek(p)))
        if(.not.custom_operator(op).and.precedence(op)/=5.and. &
           op/='+'.and.op/='-'.and.op/='*'.and.op/='/'.and.op/='**') &
            call error(p,'Unsupported defined operator')
        p%p=p%p+1;call expect(p,')');call finish_line(p)
        do j=1,p%prog%no
            if(p%prog%operators(j)%module_id==m.and.p%prog%operators(j)%op==op) &
                call error(p,'Duplicate operator interface')
        end do
        if(p%prog%no==max_operators) then
            call error(p,'Operator interface limit exceeded');return
        end if
        p%prog%no=p%prog%no+1;o=p%prog%no
        p%prog%operators(o)%op=op;p%prog%operators(o)%module_id=m
        p%prog%operators(o)%line=line;p%prog%operators(o)%column=col
        do while(peek(p)=='module'.and.p%diag%code==0)
            call expect(p,'module');call expect(p,'procedure')
            if(take(p,'::')) continue
            do while(p%diag%code==0)
                call read_name(p,name);n=p%prog%operators(o)%nprocedures+1
                if(n>16) then
                    call error(p,'Operator specific procedure limit exceeded (16)');return
                end if
                if(any(p%prog%operators(o)%procedure_names==name)) call error(p,'Duplicate operator specific')
                p%prog%operators(o)%nprocedures=n;p%prog%operators(o)%procedure_names(n)=name
                if(.not.take(p,',')) exit
            end do
            call finish_line(p)
        end do
        if(p%prog%operators(o)%nprocedures==0) call error(p,'Operator interface has no procedures')
        call expect(p,'end');call expect(p,'interface')
        if(take(p,'operator')) then
            call expect(p,'(')
            if(canonical_record_relation(peek(p))/=op) call error(p,'END INTERFACE operator does not match')
            p%p=p%p+1;call expect(p,')')
        end if
        call finish_line(p)
    end subroutine
    subroutine resolve_operators(p,m)
        type(parser_t),intent(inout)::p
        integer,intent(in)::m
        integer::o,j,f,a,b,k,g,n,x
        logical::derived,same,character_operand
        if(p%diag%code/=0) return
        do o=1,p%prog%no
            if(p%prog%operators(o)%module_id/=m) cycle
            do j=1,p%prog%operators(o)%nprocedures
                f=0
                do k=1,p%prog%np
                    if(p%prog%procedures(k)%module_id/=m.or.p%prog%procedures(k)%parent_procedure/=0) cycle
                    if(p%prog%procedures(k)%name==p%prog%operators(o)%procedure_names(j)) f=k
                end do
                if(f==0) then
                    call error(p,'Operator specific procedure is absent');return
                end if
                n=size(p%prog%procedures(f)%args)
                if(p%prog%procedures(f)%is_subroutine.or.n<1.or.n>2) then
                    call error(p,'Defined operators require one- or two-argument functions');return
                end if
                if(.not.custom_operator(trim(p%prog%operators(o)%op)).and.n/=2) then
                    if(p%prog%operators(o)%op/='+'.and.p%prog%operators(o)%op/='-')then
                        call error(p,'Only + and - intrinsic-symbol overloads may have one operand');return
                    end if
                end if
                derived=.false.;character_operand=.false.
                do k=1,n
                    a=p%prog%procedures(f)%args(k)
                    if(p%prog%symbols(a)%is_optional) then
                        call error(p,'Defined operator arguments cannot be OPTIONAL');return
                    end if
                    if(p%prog%symbols(a)%dummy_intent/=1) then
                        call error(p,'Defined operator arguments must have INTENT(IN)');return
                    end if
                    derived=derived.or.is_derived_type(p%prog%symbols(a)%typ)
                    character_operand=character_operand.or.p%prog%symbols(a)%typ==ty_character
                end do
                if(.not.custom_operator(trim(p%prog%operators(o)%op)).and..not.derived) then
                    if(n/=2.or.p%prog%operators(o)%op/='+'.or..not.character_operand) then
                        call error(p,'Intrinsic-symbol overload requires a derived type operand or CHARACTER operand for +');return
                    end if
                end if
                do k=1,j-1
                    g=p%prog%operators(o)%procedures(k)
                    if(size(p%prog%procedures(g)%args)/=n) cycle
                    same=.true.
                    do x=1,n
                        a=p%prog%procedures(f)%args(x);b=p%prog%procedures(g)%args(x)
                        if(p%prog%symbols(a)%typ/=p%prog%symbols(b)%typ.or. &
                           p%prog%symbols(a)%real_kind/=p%prog%symbols(b)%real_kind.or. &
                           p%prog%symbols(a)%rank/=p%prog%symbols(b)%rank) same=.false.
                    end do
                    if(same) then
                        call error(p,'Ambiguous operator specifics');return
                    end if
                end do
                p%prog%operators(o)%procedures(j)=f
            end do
        end do
    end subroutine
    integer function find_operator(p,op,actuals,type_owner,binding) result(f)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::op
        integer,intent(in)::actuals(:)
        integer,intent(out),optional::type_owner,binding
        integer::o,j,g,k,a,x,host,m,score,best,t
        logical::visible,match,ambiguous
        f=0;host=0;best=-1;ambiguous=.false.
        if(present(type_owner))type_owner=0
        if(present(binding))binding=0
        if(p%scope>0) host=p%prog%procedures(p%scope)%module_id
        if(p%scope<0) host=-p%scope
        do o=1,p%prog%no
            if(p%prog%operators(o)%op/=canonical_record_relation(op)) cycle
            m=p%prog%operators(o)%module_id
            visible=host==m.and.host>0
            if(.not.visible) visible=p%prog%operators(o)%is_public.and.imported(p,m,'operator('//trim(p%prog%operators(o)%op)//')')
            if(.not.visible) cycle
            do j=1,p%prog%operators(o)%nprocedures
                g=p%prog%operators(o)%procedures(j)
                if(size(p%prog%procedures(g)%args)/=size(actuals)) cycle
                match=.true.;score=1
                do k=1,size(actuals)
                    a=p%prog%procedures(g)%args(k);x=actuals(k)
                    if(p%prog%symbols(a)%typ/=p%prog%expressions(x)%typ) match=.false.
                    if(p%prog%symbols(a)%real_kind/=p%prog%expressions(x)%real_kind) match=.false.
                    if(p%prog%symbols(a)%rank/=p%prog%expressions(x)%rank) then
                        if(p%prog%procedures(g)%is_elemental.and.p%prog%symbols(a)%rank==0) then
                            score=0
                        else
                            match=.false.
                        end if
                    end if
                end do
                if(.not.match.or.score<best) cycle
                if(score==best) then
                    ambiguous=.true.
                else
                    f=g;best=score;ambiguous=.false.
                end if
            end do
        end do
        if(present(type_owner).and.present(binding).and.size(actuals)==2)then
            t=p%prog%expressions(actuals(1))%typ-ty_derived_base
            if(t>=1.and.t<=p%prog%nt)then
                do o=1,p%prog%derived_types(t)%noperators
                    g=type_operator_candidate(p%prog,t,o,op,actuals,p%scope)
                    if(g==0)cycle
                    if(best==1)then
                        ambiguous=.true.
                    else
                        f=g;best=1;ambiguous=.false.;type_owner=t;binding=o
                    end if
                end do
            end if
        end if
        if(ambiguous) call error(p,'Ambiguous defined operator')
    end function
    logical function read_is_assignment(p) result(found)
        type(parser_t),intent(in)::p
        integer::j,level
        found=.true.
        select case(p%tokens(p%p+1)%text)
        case('=','=>','%');return
        end select
        found=.false.
        if(p%tokens(p%p+1)%text/='(') return
        level=0
        do j=p%p+1,p%n-1
            if(p%tokens(j)%kind==tk_eol.or.p%tokens(j)%kind==tk_eof) return
            if(p%tokens(j)%text=='(') level=level+1
            if(p%tokens(j)%text==')') then
                level=level-1
                if(level==0) then
                    found=p%tokens(j+1)%text=='=';return
                end if
            end if
        end do
    end function
    subroutine read_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::e,j,seen,first_token,label_value,item_limit,item_count,status
        integer,allocatable::items(:)
        character(63)::control
        logical::stream_form
        ins%op=op_read_internal;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        p%p=p%p+1;call expect(p,'(')
        if(peek(p)=='unit'.and.p%tokens(p%p+1)%text=='=') then
            p%p=p%p+1;call expect(p,'=')
        end if
        if(take(p,'*'))then
            ins%a=0;ins%op=op_read_external
        else
            ins%a=expression(p,0)
        end if
        if(p%diag%code/=0)return
        stream_form=peek(p)==')'
        if(peek(p)==','.and.p%p+2<=p%n)then
            stream_form=p%tokens(p%p+1)%text=='iostat'.and.p%tokens(p%p+2)%text=='='
        end if
        if(stream_form)then
            call stream_read_statement(p,ins);return
        end if
        call expect(p,',')
        if(peek(p)=='fmt'.and.p%tokens(p%p+1)%text=='=')then
            p%p=p%p+1;call expect(p,'=')
        end if
        if(p%tokens(p%p)%kind==tk_string) then
            ins%op=op_read_external;ins%format=peek(p);p%p=p%p+1
        else if(p%tokens(p%p)%kind==tk_name)then
            if(p%diag%code/=0)return
            if(ins%a==0)then
                call error(p,'Standard-input READ requires literal (A) format');return
            end if
            if(ins%a<1.or.ins%a>p%prog%ne)return
            if(p%prog%expressions(ins%a)%typ/=ty_integer)then
                call error(p,'Dynamic READ format requires a supported external INTEGER unit');return
            end if
            ins%format_expr=primary(p)
            if(p%diag%code/=0)return
            associate(fmt=>p%prog%expressions(ins%format_expr))
            if(fmt%kind/=ex_variable.or.fmt%typ/=ty_character.or.fmt%rank/=0.or.fmt%parenthesized)then
                call error(p,'Dynamic READ format requires a whole scalar CHARACTER name');return
            end if
            end associate
            ins%op=op_read_external
        else
            call expect(p,'*')
            if(ins%a>0.and.ins%a<=p%prog%ne) then
                if(p%prog%expressions(ins%a)%typ==ty_integer) ins%op=op_read_external
            end if
        end if
        seen=0
        do while(take(p,','))
            ! END is a reserved statement word, but a supported READ control.
            ! Consume it only here; do not relax identifier parsing globally.
            if(peek(p)=='end')then
                control='end';p%p=p%p+1
            else
                call read_name(p,control)
            end if
            call expect(p,'=')
            if(p%diag%code/=0)return
            select case(control)
            case('iostat')
                if(btest(seen,0))then
                    call error(p,'Duplicate READ IOSTAT control');return
                end if
                seen=ibset(seen,0);ins%b=expression(p,0)
            case('end')
                if(btest(seen,1))then
                    call error(p,'Duplicate READ END control');return
                end if
                seen=ibset(seen,1);first_token=p%p
                call numeric_statement_label(p,label_value)
                if(p%diag%code/=0)return
                ins%end_expr=expression(p,0)
                if(p%diag%code/=0)return
                if(p%p/=first_token+1)then
                    call error(p,'READ END requires one numeric statement label, not an expression');return
                end if
            case default
                call error(p,'READ supports only IOSTAT and bounded END controls');return
            end select
            if(p%diag%code/=0)return
        end do
        call expect(p,')')
        item_count=0;item_limit=64
        if(ins%op==op_read_external.and.ins%a>0.and..not.allocated(ins%format).and. &
           ins%format_expr==0.and.ins%end_expr==0)item_limit=max_composed_read_items
        if(p%tokens(p%p)%kind/=tk_eol) then
            allocate(items(item_limit),stat=status)
            if(status/=0)then
                call error(p,'Cannot allocate READ item list');return
            end if
            do while(p%diag%code==0)
                if((item_count==0.or.(item_count==1.and.allocated(ins%format))).and.output_do_ahead(p))then
                    e=output_item(p,1)
                else
                    e=expression(p,0)
                end if
                if(p%diag%code/=0)return
                associate(item=>p%prog%expressions(e))
                if(item%kind==ex_variable.or.item%kind==ex_element.or.item%kind==ex_section)then
                    if(p%prog%symbols(item%symbol)%is_associate)then
                        call error(p,'ASSOCIATE names are read-only in this subset');return
                    end if
                end if
                end associate
                if(item_count==item_limit)then
                    if(item_limit==max_composed_read_items)then
                        call error(p,'Composed external READ item limit exceeded (1024)')
                    else
                        call error(p,'READ item limit exceeded (64)')
                    end if
                    return
                end if
                item_count=item_count+1;items(item_count)=e
                if(.not.take(p,',')) exit
            end do
        end if
        if(item_count==0)then
            allocate(ins%items(0))
        else
            allocate(ins%items(item_count),stat=status)
            if(status/=0)then
                call error(p,'Cannot allocate validated READ item list');return
            end if
            ins%items=items(:item_count)
        end if
        ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(p%diag%code/=0) return
        if(ins%end_expr/=0)then
            if(ins%op/=op_read_external.or.allocated(ins%format).or.ins%format_expr/=0)then
                call error(p,'READ END requires list-directed external READ');return
            end if
            if(ins%a==0.and..not.valid_standard_scalar_read(p%prog,ins))then
                call error(p,'Standard-input READ END requires scalar MAIN destinations');return
            end if
        end if
        if(ins%op==op_read_external) then
            if(.not.valid_external_read(p%prog,ins)) then
                call error(p,'External READ requires an INTEGER unit variable, supported named PARAMETER or bare positive default INTEGER literal, list-directed whole local numeric or CHARACTER targets or one CHARACTER or numeric element or numeric matrix row or rank-three final-axis slice optionally preceded by a whole CHARACTER vector, or scalar list-directed standard input, or literal positive-width (Iw,...) with optional trailing A for distinct scalar targets, or bounded (A) or (Aw) for scalar CHARACTER or local CHARACTER element without user-call or IOSTAT-dependent indices, and optional INTEGER IOSTAT outside PURE/SIMPLE or ordinary ELEMENTAL procedures');return
            end if
        else
            if(.not.valid_internal_read(p%prog,ins)) then
                if(size(ins%items)>0)then
                    if(p%prog%expressions(ins%items(1))%kind==ex_output_do)then
                        call error(p,'Bounded internal READ implied-DO requires one local CHARACTER(1) object, a local INTEGER counter starting at literal 1 with no step, a separate literal or local INTEGER limit, and one whole intrinsic target, flat numeric scalar record, or distinct fields of one flat numeric scalar record');return
                    end if
                end if
                if(ins%a>0.and.ins%a<=p%prog%ne)then
                    if(p%prog%expressions(ins%a)%kind==ex_element.and.p%prog%expressions(ins%a)%typ==ty_character)then
                        call error(p,'Internal READ requires a scalar CHARACTER variable or complete owned CHARACTER element with independent INTEGER arithmetic indices, distinct whole local numeric or CHARACTER targets, rank-one sections or scalar-record allocatable component elements with independent INTEGER arithmetic bounds, and optional INTEGER IOSTAT');return
                    end if
                end if
                call error(p,'Internal READ requires a scalar CHARACTER variable or bounded substring with independent local INTEGER bounds, distinct whole local numeric or CHARACTER targets, rank-one sections or scalar-record allocatable component elements with independent INTEGER arithmetic indices/bounds, and optional INTEGER IOSTAT');return
            end if
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine stream_read_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer::a,j
        ins%op=op_read_stream;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(ins%a<1.or.ins%a>p%prog%ne)then
            call error(p,'Virtual stream READ requires a scalar INTEGER unit expression');return
        end if
        associate(unit=>p%prog%expressions(ins%a))
        if(unit%kind==ex_variable.and..not.unit%parenthesized)ins%symbol=unit%symbol
        end associate
        if(take(p,','))then
            call expect(p,'iostat');call expect(p,'=')
            ins%c=expression(p,0)
            if(p%diag%code/=0)return
            if(.not.valid_allocation_output(p%prog,ins%c,ty_integer,p%scope))then
                call error(p,'READ IOSTAT requires a writable local INTEGER scalar');return
            end if
            if(any(p%active_do==p%prog%expressions(ins%c)%symbol))then
                call error(p,'READ IOSTAT cannot modify an active DO variable');return
            end if
        end if
        call expect(p,')')
        if(p%diag%code/=0)return
        allocate(ins%items(0))
        if(p%tokens(p%p)%kind/=tk_eol)then
            do while(p%diag%code==0)
                a=expression(p,0)
                if(p%diag%code/=0)return
                if(size(ins%items)>=64)then
                    call error(p,'READ item limit exceeded');return
                end if
                associate(item=>p%prog%expressions(a))
                if(item%kind/=ex_variable.or.item%parenthesized)then
                    call error(p,'Virtual stream READ targets must be whole variables');return
                end if
                if(any(p%active_do==item%symbol))then
                    call error(p,'READ cannot modify an active DO variable');return
                end if
                end associate
                ins%items=[ins%items,a]
                if(.not.take(p,','))exit
            end do
        end if
        if(.not.valid_stream_read(p%prog,ins))then
            call error(p,'Unsupported virtual stream READ controls, targets or procedure context');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine connection_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::roots(10),seen,slot,j,e,first_token,label_value
        character(63)::key
        logical::opening,named
        opening=peek(p)=='open'
        ins%op=op_close_keep
        if(opening)ins%op=op_open_read
        ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column;ins%scope=p%scope
        ins%lexical_block=p%lexical_block
        p%p=p%p+1;roots=0;seen=0;named=.false.
        call expect(p,'(')
        do while(p%diag%code==0)
            if(p%tokens(p%p+1)%text=='=')then
                named=.true.;call read_name(p,key);call expect(p,'=')
                select case(key)
                case('unit');slot=1
                case('newunit')
                    if(.not.opening)then
                        call error(p,'NEWUNIT is supported only for OPEN');return
                    end if
                    slot=8
                case('file');slot=2
                case('iostat');slot=3
                case('action');slot=4
                case('status');slot=5
                case('position');slot=6
                case('err')
                    if(.not.opening)then
                        call error(p,'ERR is supported only for bounded virtual OPEN');return
                    end if
                    slot=7
                case('access','form')
                    if(.not.opening)then
                        call error(p,'ACCESS and FORM are supported only for virtual OPEN');return
                    end if
                    slot=9
                    if(key=='form')slot=10
                case default
                    call error(p,'Only virtual OPEN UNIT or NEWUNIT/FILE/ACTION/STATUS/POSITION/IOSTAT/ERR and CLOSE UNIT/STATUS/IOSTAT are supported');return
                end select
            else
                if(named.or.seen/=0)then
                    call error(p,'Only the first UNIT control may be positional');return
                end if
                slot=1
            end if
            if(btest(seen,slot-1))then
                call error(p,'Duplicate OPEN/CLOSE control');return
            end if
            first_token=p%p
            if(slot==7)then
                call numeric_statement_label(p,label_value)
                if(p%diag%code/=0)return
            end if
            e=expression(p,0)
            if(p%diag%code/=0)return
            if(slot==7.and.p%p/=first_token+1)then
                call error(p,'OPEN ERR requires one numeric statement label, not an expression');return
            end if
            roots(slot)=e;seen=ibset(seen,slot-1)
            if(.not.take(p,','))exit
        end do
        call expect(p,')')
        if(p%diag%code/=0)return
        if(opening)then
            if((btest(seen,0).eqv.btest(seen,7)).or..not.btest(seen,1))then
                call error(p,'Virtual OPEN requires exactly one of UNIT or NEWUNIT, FILE and bounded ACTION/STATUS/POSITION controls');return
            end if
            if(btest(seen,7))then
                ins%d=1;roots(1)=roots(8)
            end if
            ins%err_expr=roots(7)
            ins%items=[roots(4),roots(5)]
            if(roots(6)/=0)ins%items=[roots(4),roots(5),roots(6)]
            ! Preserve the existing read opcode when its exact selector contract
            ! holds; the write validator checks its independent raw selectors.
            ins%a=roots(1);ins%b=roots(2);ins%c=roots(3)
            if(roots(9)/=0.or.roots(10)/=0)then
                if(roots(9)==0.or.roots(10)==0)then
                    call error(p,'Virtual stream OPEN requires both ACCESS and FORM');return
                end if
                ins%items=[roots(4),roots(5),roots(6),roots(9),roots(10)]
                if(.not.valid_registry_inquire(p%prog,ins))ins%op=op_open_write
            else if(.not.valid_registry_inquire(p%prog,ins))then
                ins%op=op_open_write
                ins%items=[roots(4),roots(5),roots(6)]
            end if
        else
            if(seen/=1.and.seen/=5.and.seen/=17.and.seen/=21)then
                call error(p,'Virtual CLOSE supports UNIT, optional STATUS KEEP and IOSTAT');return
            end if
            allocate(ins%items(0))
            if(roots(5)/=0)then
                ins%items=[roots(5)]
                associate(status=>p%prog%expressions(roots(5)))
                if(status%kind==ex_literal.and.status%typ==ty_character.and..not.status%parenthesized)then
                    if(allocated(status%value%s))then
                        if(lower(trim(status%value%s))=='delete')ins%op=op_close_delete
                    end if
                end if
                end associate
            end if
        end if
        ins%a=roots(1);ins%b=roots(2);ins%c=roots(3)
        ! The dynamic form deliberately has no other OPEN selectors. Keep
        ! literal and PARAMETER ACTION on the existing formatted paths.
        if(opening.and.(seen==11.or.seen==15))then
            if(.not.valid_registry_inquire(p%prog,ins))then
                associate(action=>p%prog%expressions(roots(4)))
                if(action%kind==ex_variable.and..not.action%parenthesized.and. &
                   action%typ==ty_character.and.action%rank==0.and. &
                   action%symbol>=1.and.action%symbol<=p%prog%ns)then
                    if(.not.p%prog%symbols(action%symbol)%is_parameter)then
                        ins%op=op_open_action
                        ins%items=[roots(4)]
                    end if
                end if
                end associate
            end if
        end if
        if(.not.valid_registry_inquire(p%prog,ins))then
            call error(p,'Invalid virtual OPEN/CLOSE controls or procedure context');return
        end if
        if(ins%c/=0)then
            if(any(p%active_do==p%prog%expressions(ins%c)%symbol))then
                call error(p,'OPEN/CLOSE IOSTAT cannot modify an active DO variable');return
            end if
        end if
        if(ins%d==1)then
            e=p%prog%expressions(ins%a)%symbol
            if(any(p%active_do==e))then
                call error(p,'OPEN NEWUNIT cannot modify an active DO variable');return
            end if
            call check_module_write(p,e)
            if(p%diag%code/=0)return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine inquire_name_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::j,e,seen,slot,roots(8)
        character(63)::key
        ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        ins%scope=p%scope;p%p=p%p+1;seen=0;roots=0
        call expect(p,'(')
        do while(p%diag%code==0)
            call read_name(p,key);call expect(p,'=')
            if(p%diag%code/=0)return
            select case(key)
            case('unit');slot=1
            case('name');slot=2
            case('file');slot=3
            case('number');slot=4
            case('opened');slot=5
            case('iostat');slot=6
            case('exist');slot=7
            case('action');slot=8
            case default
                call error(p,'INQUIRE supports UNIT/NAME, FILE/NUMBER, FILE/EXIST or UNIT/OPENED with optional IOSTAT');return
            end select
            if(btest(seen,slot-1))then
                call error(p,'Duplicate INQUIRE control');return
            end if
            e=expression(p,0)
            if(p%diag%code/=0)return
            roots(slot)=e;seen=ibset(seen,slot-1)
            if(.not.take(p,','))exit
        end do
        call expect(p,')')
        if(p%diag%code/=0)return
        select case(seen)
        case(3)
            ins%op=op_inquire_name;ins%a=roots(1);ins%b=roots(2)
            if(.not.valid_inquire_name(p%prog,ins))then
                call error(p,'INQUIRE NAME requires an INTEGER unit variable and a whole local writable scalar CHARACTER target outside PURE, SIMPLE or implicit ELEMENTAL procedures');return
            end if
        case(19)
            ins%op=op_inquire_opened_name;ins%a=roots(1);ins%b=roots(2);ins%c=roots(5)
            if(.not.valid_inquire_opened_name(p%prog,ins))then
                call error(p,'INQUIRE UNIT/NAME/OPENED requires an INTEGER variable and distinct writable scalar outputs');return
            end if
        case(12,44)
            ins%op=op_inquire_file;ins%a=roots(3);ins%b=roots(4);ins%c=roots(6)
        case(129)
            ins%op=op_inquire_unit_action;ins%a=roots(1);ins%b=roots(8)
            ins%lexical_block=p%lexical_block
            if(.not.valid_inquire_unit_action(p%prog,ins))then
                call error(p,'INQUIRE UNIT/ACTION requires an INTEGER unit and a private fixed CHARACTER result');return
            end if
        case(140)
            ins%op=op_inquire_number_action;ins%a=roots(3);ins%b=roots(4);ins%c=roots(8)
            ins%lexical_block=p%lexical_block
            if(.not.valid_inquire_number_action(p%prog,ins))then
                call error(p,'INQUIRE FILE/NUMBER/ACTION requires distinct writable scalar INTEGER and CHARACTER outputs');return
            end if
            if(any(p%active_do==p%prog%expressions(ins%b)%symbol))then
                call error(p,'INQUIRE NUMBER cannot modify an active DO variable');return
            end if
        case(156)
            ins%op=op_inquire_file_opened_number_action
            ins%a=roots(3);ins%b=roots(4);ins%c=roots(8);ins%d=roots(5)
            ins%lexical_block=p%lexical_block
            if(.not.valid_inquire_file_opened_number_action(p%prog,ins))then
                call error(p,'INQUIRE FILE/OPENED/NUMBER/ACTION requires distinct writable scalar outputs');return
            end if
            if(any(p%active_do==p%prog%expressions(ins%b)%symbol))then
                call error(p,'INQUIRE NUMBER cannot modify an active DO variable');return
            end if
        case(17,49)
            ins%op=op_inquire_opened;ins%a=roots(1);ins%b=roots(5);ins%c=roots(6)
        case(68,100)
            ins%op=op_inquire_exist;ins%a=roots(3);ins%b=roots(7);ins%c=roots(6)
        case default
            call error(p,'INQUIRE supports UNIT/NAME, FILE/NUMBER, FILE/EXIST or UNIT/OPENED with optional IOSTAT');return
        end select
        if(ins%op/=op_inquire_name.and.ins%op/=op_inquire_opened_name.and.ins%op/=op_inquire_number_action.and. &
           ins%op/=op_inquire_file_opened_number_action.and.ins%op/=op_inquire_unit_action)then
            if(.not.valid_registry_inquire(p%prog,ins))then
                call error(p,'Invalid registry INQUIRE input, writable outputs, aliases or procedure context');return
            end if
        end if
        if(ins%op==op_inquire_exist.and.ins%c/=0)then
            if(any(p%active_do==p%prog%expressions(ins%c)%symbol))then
                call error(p,'INQUIRE EXIST IOSTAT cannot modify an active DO variable');return
            end if
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine backspace_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::j
        logical::parentheses
        ins%op=op_backspace;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        ins%scope=p%scope;p%p=p%p+1;parentheses=take(p,'(')
        if(parentheses.and.peek(p)=='unit'.and.p%tokens(p%p+1)%text=='=') p%p=p%p+2
        ins%a=expression(p,0)
        if(parentheses) then
            if(take(p,',')) then
                call expect(p,'iostat');call expect(p,'=');ins%b=expression(p,0)
            end if
            call expect(p,')')
        end if
        if(p%diag%code/=0) return
        if(.not.valid_backspace(p%prog,ins)) then
            call error(p,'BACKSPACE requires an INTEGER unit variable and optional distinct local INTEGER IOSTAT outside PURE/SIMPLE procedures');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine rewind_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::j
        logical::parentheses
        ins%op=op_rewind;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        ins%scope=p%scope;p%p=p%p+1;parentheses=take(p,'(')
        if(parentheses.and.peek(p)=='unit'.and.p%tokens(p%p+1)%text=='=') p%p=p%p+2
        ins%a=expression(p,0)
        if(parentheses) then
            if(take(p,',')) then
                call expect(p,'iostat');call expect(p,'=');ins%b=expression(p,0)
            end if
            call expect(p,')')
        end if
        if(p%diag%code/=0) return
        if(.not.valid_rewind(p%prog,ins)) then
            call error(p,'REWIND requires an INTEGER unit variable and optional distinct local INTEGER IOSTAT outside PURE/SIMPLE procedures');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    logical function output_do_ahead(p) result(found)
        type(parser_t),intent(in)::p
        integer::j,level
        found=.false.;level=0
        if(p%tokens(p%p)%kind/=tk_op.or.peek(p)/='(') return
        do j=p%p,p%n-2
            if(p%tokens(j)%kind==tk_eol.or.p%tokens(j)%kind==tk_eof) return
            if(p%tokens(j)%kind/=tk_op) cycle
            if(p%tokens(j)%text=='(') level=level+1
            if(p%tokens(j)%text==')') then
                level=level-1
                if(level==0) return
            end if
            if(level/=1.or.p%tokens(j)%text/=',') cycle
            if(p%tokens(j+1)%kind/=tk_name.or.p%tokens(j+2)%kind/=tk_op) cycle
            if(p%tokens(j+2)%text=='=') then
                found=.true.;return
            end if
        end do
    end function
    recursive integer function output_item(p,depth,allow_implicit_write_counter) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::depth
        logical,optional,intent(in)::allow_implicit_write_counter
        type(expr_t)::e,leaf
        integer::a,s,synthetic
        root=0;synthetic=0
        if(.not.output_do_ahead(p)) then
            root=expression(p,0);return
        end if
        if(depth>max_output_do_depth) then
            call error(p,'Output implied-DO nesting limit exceeded (8)');return
        end if
        e%kind=ex_output_do;e%typ=ty_integer;e%scope=p%scope
        e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
        call expect(p,'(');allocate(e%args(0))
        if(present(allow_implicit_write_counter))then
            if(allow_implicit_write_counter.and.depth==1.and.p%scope==0.and.p%lexical_block==0.and.p%p+3<=p%n)then
                ! Only the exact bare same-name object may own an implicit
                ! output-only index. No ordinary variable lookup is widened.
                if(p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text==','.and. &
                   p%tokens(p%p+2)%kind==tk_name.and.p%tokens(p%p)%text==p%tokens(p%p+2)%text.and. &
                   p%tokens(p%p+3)%text=='=')then
                    s=find_symbol(p,peek(p),include_inactive_implicit_do=.true.)
                    if(s==0.and.p%diag%code==0)call add_default_main_do_index(p,s,output_control=p%p+2)
                    if(s>0)then
                        if(p%prog%symbols(s)%is_implicit_main_do.and..not.any(p%active_do==s))synthetic=s
                    end if
                end if
            end if
        end if
        if(synthetic>0)then
            call set_variable_expr(p,synthetic,leaf)
            leaf%line=p%tokens(p%p)%line;leaf%column=p%tokens(p%p)%column
            a=add_expr(p,leaf);e%args=[a];p%p=p%p+2
        else
        do while(p%diag%code==0)
            a=output_item(p,depth+1)
            if(p%diag%code/=0) return
            e%args=[e%args,a]
            if(size(e%args)>64) then
                call error(p,'Output implied-DO object limit exceeded (64)');return
            end if
            call expect(p,',')
            if(p%diag%code/=0) return
            if(p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text=='=') exit
        end do
        end if
        if(p%diag%code/=0)return
        s=synthetic
        if(s==0)s=find_symbol(p,peek(p))
        e%symbol=s
        if(s==0.or.any(p%active_do==s)) then
            call error(p,'Output implied-DO requires a declared inactive local INTEGER counter');return
        end if
        p%p=p%p+1;call expect(p,'=')
        e%left=expression(p,0);call expect(p,',');e%right=expression(p,0)
        if(take(p,',')) e%stride=expression(p,0)
        call expect(p,')')
        if(p%diag%code/=0) return
        root=add_expr(p,e)
        if(p%diag%code/=0) return
        if(.not.valid_output_do(p%prog,root)) &
            call error(p,'Unsupported output implied-DO counter, controls, objects or nested counter reuse')
    end function
    subroutine internal_write_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::s,a,j,t,f,ctl
        logical::has_format,component_file,stream_form,substring_file
        ins%op=op_write_internal;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        p%p=p%p+1;call expect(p,'(')
        if(peek(p)=='unit'.and.p%tokens(p%p+1)%text=='=') then
            p%p=p%p+1;call expect(p,'=')
        end if
        if(p%tokens(p%p)%kind==tk_op.and.peek(p)=='*') then
            p%p=p%p+1
            call stdout_write_statement(p,ins)
            return
        end if
        s=0
        if(p%tokens(p%p)%kind==tk_name)s=find_symbol(p,peek(p))
        if(p%diag%code/=0)return
        if(s>0)then
            if(p%tokens(p%p+1)%text==',')then
                if(valid_standard_output_unit(p%prog,s,p%scope))then
                    ins%symbol=s;p%p=p%p+1
                    call stdout_write_statement(p,ins)
                    return
                end if
            end if
        end if
        f=0
        do t=1,p%prog%nt
            if(p%prog%derived_types(t)%write_procedure==p%scope.and.p%scope>0)f=p%scope
        end do
        t=0
        if(s>0)t=p%prog%symbols(s)%typ
        component_file=is_derived_type(t).and.p%tokens(p%p+1)%text=='%'
        substring_file=.false.
        if(component_file)then
            ins%a=expression(p,0)
            if(p%diag%code/=0)return
            if(.not.valid_internal_write_component_element(p%prog,ins%a,s,p%scope))then
                call error(p,'Internal WRITE component unit requires one writable CHARACTER element');return
            end if
        else if(t/=ty_character)then
            if(f==0)then
                if(p%scope>0)then
                    if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple)then
                        call error(p,'External WRITE is forbidden in PURE or SIMPLE procedures');return
                    end if
                end if
                ins%a=expression(p,0)
                if(p%diag%code/=0)return
                ins%symbol=0
                associate(unit=>p%prog%expressions(ins%a))
                if(unit%kind==ex_variable.and..not.unit%parenthesized)ins%symbol=unit%symbol
                end associate
                if(.not.valid_write_output_unit(p%prog,ins%a,ins%symbol,p%scope))then
                    call error(p,'WRITE unit requires a supported scalar INTEGER expression');return
                end if
                stream_form=peek(p)==')'
                if(peek(p)==','.and.p%p+2<=p%n)then
                    stream_form=p%tokens(p%p+1)%text=='iostat'.and.p%tokens(p%p+2)%text=='='
                end if
                if(stream_form)then
                    call stream_write_statement(p,ins)
                else
                    call stdout_write_statement(p,ins)
                end if
                return
            end if
            if(s/=p%prog%procedures(f)%args(2).or.p%tokens(p%p+1)%text/=',')then
                call error(p,'Defined WRITE must use its UNIT dummy');return
            end if
            ins%op=op_write_defined
        else if(p%prog%symbols(s)%is_parameter.or.p%prog%symbols(s)%dummy_intent==1)then
            call error(p,'Internal WRITE requires a writable scalar CHARACTER variable');return
        end if
        ins%symbol=s
        if(.not.component_file)then
            if(ins%op==op_write_internal.and.p%prog%symbols(s)%rank>0)then
                ins%a=expression(p,0)
                if(p%diag%code/=0)return
                if(.not.valid_internal_write_element(p%prog,ins%a,s,p%scope))then
                    call error(p,'Internal WRITE array unit requires one whole writable CHARACTER element');return
                end if
            else if(ins%op==op_write_internal.and.p%tokens(p%p+1)%text=='(')then
                substring_file=.true.
                ins%a=expression(p,0)
                if(p%diag%code/=0)return
                if(.not.valid_internal_write_substring(p%prog,ins%a,s,p%scope))then
                    call error(p,'Internal WRITE substring unit requires a writable fixed-length local CHARACTER scalar');return
                end if
            else
                p%p=p%p+1
            end if
        end if
        call expect(p,',')
        if(peek(p)=='fmt'.and.p%tokens(p%p+1)%text=='=') then
            p%p=p%p+1;call expect(p,'=')
        end if
        call output_format(p,ins,has_format,ins%op==op_write_internal)
        if(.not.has_format) then
            call error(p,'Internal WRITE requires a literal format or scalar CHARACTER name');return
        end if
        if(ins%op==op_write_defined.and.ins%format_expr/=0) then
            call error(p,'Defined child WRITE requires a constant format');return
        end if
        if(ins%op==op_write_defined) then
            do while(take(p,','))
                ctl=0
                if(take(p,'iostat')) then
                    ctl=5
                else if(take(p,'iomsg')) then
                    ctl=6
                else
                    call error(p,'Defined child WRITE supports IOSTAT and IOMSG only');return
                end if
                call expect(p,'=');a=find_symbol(p,peek(p))
                if(a/=p%prog%procedures(f)%args(ctl)) then
                    call error(p,'Defined child WRITE controls must use their matching dummies');return
                end if
                p%p=p%p+1
                if(ctl==5) then
                    if(ins%a/=0) call error(p,'Repeated IOSTAT control')
                    ins%a=a
                else
                    if(ins%b/=0) call error(p,'Repeated IOMSG control')
                    ins%b=a
                end if
            end do
        end if
        call expect(p,')');allocate(ins%items(0))
        if(p%tokens(p%p)%kind/=tk_eol) then
            do while(p%diag%code==0)
                a=output_item(p,1);if(p%diag%code/=0) return
                ins%items=[ins%items,a]
                if(size(ins%items)>64) call error(p,'Internal WRITE item limit exceeded')
                if(.not.take(p,',')) exit
            end do
        end if
        if(p%diag%code/=0)return
        ins%scope=p%scope;ins%lexical_block=p%lexical_block
        do j=1,size(ins%items)
            a=ins%items(j)
            if(.not.is_derived_type(p%prog%expressions(a)%typ))cycle
            if(internal_formatted_record_width(p%prog,ins,a)==0)then
                call error(p,'Derived internal WRITE requires a fixed private CHARACTER result and flat readonly scalar records')
                return
            end if
        end do
        if(ins%op==op_write_internal.and.ins%a/=0)then
            if(.not.valid_internal_write_values(p%prog,ins))then
                if(component_file)then
                    call error(p,'Internal WRITE component element does not support user function references')
                else if(substring_file)then
                    call error(p,'Internal WRITE substring does not support user function references')
                else
                    call error(p,'Internal WRITE element does not support IMPURE function references')
                end if
                return
            end if
        end if
        if(allocated(ins%format)) call validate_output_format(p,ins)
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine stream_write_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer::a,j
        ins%op=op_write_stream;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(take(p,','))then
            call expect(p,'iostat');call expect(p,'=')
            ins%c=expression(p,0)
            if(p%diag%code/=0)return
            if(.not.valid_allocation_output(p%prog,ins%c,ty_integer,p%scope))then
                call error(p,'WRITE IOSTAT requires a writable local INTEGER scalar');return
            end if
            if(any(p%active_do==p%prog%expressions(ins%c)%symbol))then
                call error(p,'WRITE IOSTAT cannot modify an active DO variable');return
            end if
        end if
        call expect(p,')')
        if(p%diag%code/=0)return
        allocate(ins%items(0))
        if(p%tokens(p%p)%kind/=tk_eol)then
            do while(p%diag%code==0)
                a=expression(p,0)
                if(p%diag%code/=0)return
                if(size(ins%items)>=64)then
                    call error(p,'WRITE item limit exceeded');return
                end if
                ins%items=[ins%items,a]
                if(.not.take(p,','))exit
            end do
        end if
        if(.not.valid_stream_write(p%prog,ins))then
            call error(p,'Unsupported virtual stream WRITE controls, items or procedure context');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine stdout_write_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer::a,j,format_label
        logical::has_format,extra_control
        ! The default output unit supports a bounded optional ADVANCE control.
        ! Use PRINT's opcode so staging, formats, purity and recursive-I/O
        ! guards remain one runtime contract, not a second output backend.
        ins%op=op_print;format_label=0;extra_control=.false.
        call expect(p,',')
        if(peek(p)=='fmt'.and.p%tokens(p%p+1)%text=='=') then
            p%p=p%p+1;call expect(p,'=')
        end if
        if(p%tokens(p%p)%kind==tk_integer)then
            if(p%lexical_block/=0)then
                call error(p,'Numeric FORMAT labels require advancing external WRITE outside BLOCK');return
            end if
            call numeric_statement_label(p,format_label)
            if(p%diag%code/=0)return
            p%p=p%p+1
            if(peek(p)/=')')then
                call error(p,'Numeric FORMAT label must be the last WRITE control');return
            end if
            ! Reserve formatted item handling before the forward reference
            ! resolves; the empty placeholder never enters published IR.
            ins%format='';has_format=.true.
        else if(peek(p)=='merge'.and.p%tokens(p%p+1)%text=='(')then
            a=expression(p,0)
            if(p%diag%code/=0)return
            if(.not.valid_computed_write_format(p%prog,a,p%scope,p%lexical_block))then
                call error(p,'WRITE format MERGE requires two equal-length CHARACTER literals and a local scalar LOGICAL mask')
                return
            end if
            ins%format_expr=a;has_format=.true.
        else
            call output_format(p,ins,has_format)
        end if
        if(.not.has_format) then
            if(.not.take(p,'*')) then
                call error(p,'Standard-output WRITE requires * or a literal format or scalar CHARACTER name');return
            end if
        end if
        if(take(p,',')) then
            extra_control=.true.
            if(peek(p)=='iostat')then
                if(ins%a==0)then
                    call error(p,'Virtual WRITE IOSTAT requires a runtime INTEGER unit expression');return
                end if
                p%p=p%p+1;call expect(p,'=')
                ins%c=expression(p,0);ins%op=op_write_external
                if(p%diag%code/=0)return
                if(.not.valid_allocation_output(p%prog,ins%c,ty_integer,p%scope))then
                    call error(p,'WRITE IOSTAT requires a writable local INTEGER scalar');return
                end if
                if(any(p%active_do==p%prog%expressions(ins%c)%symbol))then
                    call error(p,'WRITE IOSTAT cannot modify an active DO variable');return
                end if
            else
            call expect(p,'advance');call expect(p,'=')
            if(.not.has_format) then
                call error(p,'ADVANCE requires an explicit format');return
            end if
            a=expression(p,0)
            if(p%diag%code/=0)return
            if(.not.valid_advance_expression(p%prog,a,p%scope))then
                call error(p,'ADVANCE requires a bounded scalar default CHARACTER pure expression');return
            end if
            if(p%prog%expressions(a)%kind==ex_literal.and..not.p%prog%expressions(a)%parenthesized)then
                select case(lower(trim(p%prog%expressions(a)%value%s)))
                case('yes');ins%advance_mode=0
                case('no');ins%advance_mode=1
                case default
                    call error(p,'ADVANCE value must be YES or NO');return
                end select
            else
                ins%advance_expr=a
            end if
            end if
        end if
        call expect(p,')')
        if(p%diag%code/=0) return
        allocate(ins%items(0))
        if(p%tokens(p%p)%kind/=tk_eol) then
            do while(p%diag%code==0)
                p%nested_output_parse=allocated(ins%format).and.ins%op==op_print.and.ins%a>0.and..not.extra_control
                a=output_item(p,1,allow_implicit_write_counter=.true.)
                p%nested_output_parse=.false.
                if(p%diag%code/=0) return
                ins%items=[ins%items,a]
                if(size(ins%items)>64) then
                    call error(p,'WRITE item limit exceeded');return
                end if
                if(.not.take(p,',')) exit
            end do
        end if
        if(ins%a==0.and.valid_stderr_unit(p%prog,ins%symbol,p%scope))then
            if(.not.valid_stderr_output_items(p%prog,ins))then
                call error(p,'WRITE to ERROR_UNIT requires intrinsic items');return
            end if
        end if
        call check_default_record_outputs(p,ins,allow_static_record=.not.extra_control)
        call finish_line(p)
        if(format_label==0.and.allocated(ins%format).and.p%diag%code==0) call validate_output_format(p,ins)
        if(p%diag%code/=0) return
        if(ins%op==op_write_external)then
            ins%scope=p%scope
            if(.not.valid_external_write(p%prog,ins))then
                call error(p,'Unsupported virtual external WRITE controls, items or procedure context');return
            end if
        end if
        j=emit(p,ins)
        if(p%diag%code/=0.or.format_label==0)return
        if(p%format_ref_count==max_format_references)then
            call fail(p%diag,'Numeric FORMAT reference limit exceeded (512)',ins%line,ins%column);return
        end if
        a=p%format_ref_count+1;p%format_ref_count=a
        p%format_refs(a)=format_label;p%format_pcs(a)=j
    end subroutine
    subroutine read_name(p,name)
        type(parser_t),intent(inout)::p
        character(63),intent(out)::name
        name=''
        if(p%diag%code/=0) return
        if(p%tokens(p%p)%kind/=tk_name.or.reserved(peek(p))) then
            call error(p,'Expected a nonreserved name'); return
        end if
        name=peek(p); p%p=p%p+1
    end subroutine
    subroutine read_construct_name(p,name)
        type(parser_t),intent(inout)::p
        character(63),intent(out)::name
        name=''
        if(p%diag%code/=0)return
        if(p%tokens(p%p)%kind/=tk_name.or.len(peek(p))>63)then
            call error(p,'Expected a construct name');return
        end if
        name=peek(p);p%p=p%p+1
    end subroutine
    subroutine use_statement(p)
        type(parser_t),intent(inout)::p
        integer::prior_slot,category,origin_id
        integer::m,lin,j,u,a,k,ios,previous,other_names
        character(63)::name,item,remote
        logical::intrinsic,non_intrinsic,found,only,wildcard
        character(16),parameter::environment_names(*)=[character(16):: &
            'real32','real64','real128','int8','int16','int32','int64','integer_kinds','output_unit','error_unit']
        lin=p%tokens(p%p)%line
        call expect(p,'use'); intrinsic=.false.;non_intrinsic=.false.
        if(take(p,',')) then
            if(take(p,'intrinsic')) then
                intrinsic=.true.
            else
                call expect(p,'non_intrinsic');non_intrinsic=.true.
            end if
            call expect(p,'::')
        else if(take(p,'::')) then
            ! Optional separator with omitted module nature.
        end if
        call read_name(p,name)
        if(p%diag%code/=0) return
        ! A previously defined source module wins when nature is omitted.
        ! Explicit INTRINSIC bypasses it; NON_INTRINSIC never falls back.
        if((name=='iso_fortran_env'.or.name=='ieee_arithmetic').and..not.intrinsic.and..not.non_intrinsic) then
            intrinsic=.true.
            do m=1,p%prog%nm
                if(p%prog%modules(m)==name) intrinsic=.false.
            end do
        end if
        if(intrinsic.and.name=='ieee_arithmetic')then
            if(p%scope<0.or.p%lexical_block/=0)then
                call error(p,'IEEE_ARITHMETIC ONLY imports require main or procedure scope');return
            end if
            call expect(p,',');call expect(p,'only');call expect(p,':')
            call read_name(p,item);remote=item
            if(take(p,'=>'))call read_name(p,remote)
            if(p%diag%code/=0)return
            if(remote/='ieee_is_finite')then
                call error(p,'IEEE_ARITHMETIC supports only IEEE_IS_FINITE');return
            end if
            if(find_symbol(p,trim(item))/=0)then
                call error(p,'Duplicate intrinsic import');return
            end if
            if(p%prog%ns>=max_symbols)then
                call error(p,'Symbol limit exceeded');return
            end if
            p%prog%ns=p%prog%ns+1;a=p%prog%ns
            p%prog%symbols(a)=symbol_t(name=item,typ=ty_logical,line=lin,column=1,scope=p%scope, &
                is_intrinsic=.true.,intrinsic_import='ieee_is_finite')
            call finish_line(p);return
        end if
        if(intrinsic) then
            if(name/='iso_fortran_env') then
                call error(p,'Only intrinsic ISO_FORTRAN_ENV is supported'); return
            end if
            wildcard=p%tokens(p%p)%kind==tk_eol
            if(.not.wildcard)then
                call expect(p,','); call expect(p,'only'); call expect(p,':')
            end if
            j=0
            do while(p%diag%code==0)
                if(wildcard)then
                    j=j+1
                    if(j>size(environment_names))exit
                    remote=environment_names(j)
                    ! An unrestricted USE only imports supported, scope-valid names.
                    if(remote=='error_unit'.and.p%lexical_block/=0)cycle
                    item=remote
                else
                    call read_name(p,item)
                    remote=item
                    if(take(p,'=>')) call read_name(p,remote)
                    if(p%diag%code/=0) return
                end if
                select case(trim(remote))
                case('real32','int32'); k=4
                case('real64','int64'); k=8
                case('real128'); k=-1
                case('int8','int16'); k=-2
                case('integer_kinds'); k=0
                case('output_unit'); k=processor_output_unit
                case('error_unit')
                    if(p%lexical_block/=0)then
                        call error(p,'ERROR_UNIT imports inside BLOCK are unsupported');return
                    end if
                    k=processor_error_unit
                case default
                    call error(p,'Supported ISO_FORTRAN_ENV imports are REAL32, REAL64, REAL128, INT8, INT16, INT32, INT64, INTEGER_KINDS, OUTPUT_UNIT and ERROR_UNIT'); return
                end select
                a=find_symbol(p,trim(item))
                if(p%diag%code/=0)return
                if(a/=0)then
                    ! A matching procedure-local ERROR_UNIT import is distinct
                    ! from the module's host-associated import of the same name.
                    if(remote/='error_unit'.or.p%lexical_block/=0.or. &
                       p%prog%symbols(a)%scope==p%scope.or..not.valid_stderr_unit(p%prog,a,p%scope))then
                        call error(p,'Duplicate intrinsic import'); return
                    end if
                end if
                if(p%prog%ns==max_symbols) then
                    call error(p,'Symbol limit exceeded'); return
                end if
                p%prog%ns=p%prog%ns+1; a=p%prog%ns
                p%prog%symbols(a)=symbol_t(name=item,typ=ty_integer,line=lin,column=1)
                p%prog%symbols(a)%scope=p%scope
                p%prog%symbols(a)%is_parameter=.true.; p%prog%symbols(a)%parameter_ready=.true.
                p%prog%symbols(a)%is_intrinsic=.true.
                p%prog%symbols(a)%intrinsic_import=remote
                if(remote=='integer_kinds')then
                    ! Only kinds implemented by this interpreter are advertised.
                    p%prog%symbols(a)%rank=1
                    p%prog%symbols(a)%upper_bound=2_int64
                    p%prog%symbols(a)%constant_values=[value_t(tag=ty_integer,i=4_int64), &
                                                      value_t(tag=ty_integer,i=8_int64)]
                else
                    p%prog%symbols(a)%constant_value=value_t(tag=ty_integer,i=int(k,int64))
                end if
                if(p%scope<0) p%prog%symbols(a)%is_public=.not.p%prog%module_private(-p%scope)
                if(.not.wildcard)then
                    if(.not.take(p,',')) exit
                end if
            end do
            call finish_line(p); return
        end if
        do m=1,p%prog%nm
            if(p%prog%modules(m)==name) exit
        end do
        if(m>p%prog%nm.or.m==-p%scope) then
            call error(p,'USE requires a module defined earlier in this source'); return
        end if
        only=take(p,',');other_names=0
        if(p%scope>0)then
            associate(f=>p%prog%procedures(p%scope))
            if(standalone_external_procedure(f))then
                if(p%lexical_block/=0.or.f%parent_procedure/=0)then
                    call error(p,'Standalone USE requires procedure specification scope');return
                end if
                if(.not.only)then
                    if(.not.standalone_constant_module(p%prog,m).and..not.standalone_bare_interface_module(p%prog,m).and. &
                       .not.weighted_offset_module_access(p%prog,p%scope,m).and. &
                       .not.objective_auxiliary_module(p%prog,p%scope,m).and. &
                       .not.rank1_unused_auxiliary_module(p%prog,p%scope,m).and. &
                       .not.standalone_bare_workspace_module(p%prog,p%scope,m))then
                        call error(p,'Standalone bare USE requires a directly declared constants or interface-only module');return
                    end if
                end if
            else if(p%lexical_block/=0.or.f%parent_procedure/=0.or.m>=f%module_id.or. &
                    (.not.only.and..not.redundant_module_constants_use(p%prog,p%scope,m)))then
                call error(p,'Procedure-local use requires ONLY or repeats a bare host USE of constants');return
            end if
            end associate
        end if
        do previous=1,p%prog%nu
            if(p%prog%uses(previous)/=m.or.p%prog%use_scopes(previous)/=p%scope)cycle
            if(.not.only.or..not.p%prog%use_only(previous))then
                call error(p,'Repeated USE of the same module requires explicit ONLY lists');return
            end if
            other_names=other_names+p%prog%n_only(previous)
        end do
        if(p%prog%nu==size(p%prog%uses)) then
            call error(p,'USE association limit exceeded'); return
        end if
        p%prog%nu=p%prog%nu+1; u=p%prog%nu; p%prog%uses(u)=m; p%prog%use_lines(u)=lin
        p%prog%use_scopes(u)=p%scope
        if(only) then
            call expect(p,'only'); call expect(p,':'); p%prog%use_only(u)=.true.
            do while(p%diag%code==0.and.p%tokens(p%p)%kind/=tk_eol)
                call access_name(p,item)
                if(p%diag%code/=0)return
                a=0
                if(take(p,'=>'))then
                    if(p%scope>0)then
                        call error(p,'Procedure-local USE ONLY renames are unsupported');return
                    end if
                    if(reserved(trim(item)).or.index(item,'(')>0)then
                        call error(p,'USE ONLY rename requires an ordinary local name');return
                    end if
                    call read_name(p,remote)
                    if(p%diag%code/=0)return
                    do j=1,p%prog%ns
                        if(p%prog%symbols(j)%scope/=-m.or.p%prog%symbols(j)%name/=remote)cycle
                        if(a/=0)then
                            call error(p,'Ambiguous USE ONLY rename target: '//trim(remote));return
                        end if
                        a=j
                    end do
                    if(a==0.and.p%scope<0.and.item/=remote)then
                        call direct_split_use_identity(p%prog,m,remote,category,origin_id)
                        if(category==use_entity_generic)then
                            if(valid_use_generic_rename(p%prog,m,origin_id))a=-origin_id
                        end if
                    end if
                    if(a>=0)then
                        if(.not.valid_use_parameter_rename(p%prog,m,a))then
                            call error(p,'USE ONLY rename requires a public scalar INTEGER PARAMETER: '//trim(remote));return
                        end if
                    end if
                    if(.not.allocated(p%prog%only_rename_symbols))then
                        allocate(p%prog%only_rename_symbols(size(p%prog%only_names,1),size(p%prog%only_names,2)), &
                            source=0,stat=ios)
                        if(ios/=0)then
                            call error(p,'Unable to allocate USE ONLY rename metadata');return
                        end if
                    end if
                else
                    if(p%scope>0)then
                        if(in_standalone_external(p))then
                            if(standalone_import_only_data(p%prog,p%scope,m,item)==0.and. &
                               standalone_import_procedure(p%prog,m,item)==0.and. &
                               standalone_import_generic(p%prog,m,item)==0.and. &
                               standalone_import_interface(p%prog,m,item)==0.and. &
                               module_external_generic_slot(p%prog,m,item)==0)then
                                call error(p,'Standalone USE ONLY requires a supported direct public entity: '//trim(item))
                                return
                            end if
                        else if(procedure_use_data(p%prog,m,item)==0.and. &
                                standalone_import_procedure(p%prog,m,item)==0.and.standalone_import_generic(p%prog,m,item)==0)then
                            call error(p,'Procedure-local USE ONLY requires a directly declared public entity: '//trim(item))
                            return
                        end if
                    end if
                    found=public_parameter_export(p%prog,m,item)/=0.or.public_procedure_export(p%prog,m,item)/=0
                    if(in_standalone_external(p))found=found.or.standalone_import_interface(p%prog,m,item)>0.or. &
                        (module_external_generic_slot(p%prog,m,item)>0.and..not.p%prog%module_private(m))
                    if(p%scope==0.and..not.p%prog%module_private(m))then
                        found=found.or.module_external_interface_slot(p%prog,m,item)>0.or. &
                            module_external_generic_slot(p%prog,m,item)>0
                    end if
                    do j=1,p%prog%ns
                        if(p%prog%symbols(j)%scope/=-m.or.p%prog%symbols(j)%name/=item) cycle
                        if(p%prog%symbols(j)%is_public) found=.true.
                    end do
                    do j=1,p%prog%np
                        if(p%prog%procedures(j)%module_id/=m.or.p%prog%procedures(j)%name/=item) cycle
                        if(p%prog%procedures(j)%is_public) found=.true.
                    end do
                    do j=1,p%prog%nt
                        if(p%prog%derived_types(j)%module_id/=m.or.p%prog%derived_types(j)%name/=item) cycle
                        if(p%prog%derived_types(j)%is_public) found=.true.
                    end do
                    do j=1,p%prog%no
                        if(p%prog%operators(j)%module_id/=m) cycle
                        if('operator('//trim(p%prog%operators(j)%op)//')'/=item) cycle
                        if(p%prog%operators(j)%is_public) found=.true.
                    end do
                    do j=1,p%prog%ng
                        if(p%prog%generics(j)%module_id/=m.or.p%prog%generics(j)%name/=item) cycle
                        if(p%prog%generics(j)%is_public) found=.true.
                    end do
                    if(.not.found) then
                        call error(p,'ONLY name is absent or PRIVATE: '//trim(item)); return
                    end if
                end if
                ! Preserve each source occurrence. A repeated local
                ! token is harmless only if both are the original spelling
                ! of the same directly declared PUBLIC entity.
                do previous=1,u-1
                    if(p%prog%uses(previous)/=m.or.p%prog%use_scopes(previous)/=p%scope)cycle
                    do prior_slot=1,p%prog%n_only(previous)
                        if(p%prog%only_names(prior_slot,previous)/=item)cycle
                        if(a/=0)goto 900
                        if(allocated(p%prog%only_rename_symbols))then
                            if(p%prog%only_rename_symbols(prior_slot,previous)/=0)goto 900
                        end if
                        call direct_split_use_identity(p%prog,m,item,category,origin_id)
                        if(category==0.or.origin_id==0)goto 900
                    end do
                end do
                k=p%prog%n_only(u)
                if(k+other_names>=max_only_names) then
                    call error(p,'ONLY list limit exceeded for this module and scope'); return
                end if
                if(allocated(p%prog%only_rename_symbols))then
                    if(any(p%prog%only_names(:k,u)==item.and.(a/=0.or.p%prog%only_rename_symbols(:k,u)/=0)))then
                        call error(p,'Duplicate local name in USE ONLY rename list: '//trim(item));return
                    end if
                    p%prog%only_rename_symbols(k+1,u)=a
                end if
                p%prog%n_only(u)=k+1
                p%prog%only_names(k+1,u)=item
                if(.not.take(p,',')) exit
            end do
        end if
        call finish_line(p)
        return
900     call error(p,'Overlapping local name in repeated USE ONLY lists: '//trim(item))
    end subroutine
    logical function in_standalone_external(p) result(ok)
        type(parser_t),intent(in)::p
        ok=.false.
        if(p%scope>0.and.p%scope<=p%prog%np) &
            ok=standalone_external_procedure(p%prog%procedures(p%scope))
    end function
    logical function imported(p,m,name)
        type(parser_t),intent(in)::p
        integer,intent(in)::m
        character(*),intent(in)::name
        integer::u,host,n
        imported=.false.;host=p%scope
        if(in_standalone_external(p))return
        if(host>0)then
            u=p%prog%procedures(host)%parent_procedure
            if(u>0)then
                if(standalone_external_procedure(p%prog%procedures(u)))return
            end if
            host=-p%prog%procedures(host)%module_id
        end if
        do u=1,p%prog%nu
            if(p%prog%use_scopes(u)/=host) cycle
            if(p%prog%uses(u)/=m) cycle
            if(.not.p%prog%use_only(u))then
                imported=.true.
            else if(allocated(p%prog%only_rename_symbols))then
                n=p%prog%n_only(u)
                imported=any(p%prog%only_names(:n,u)==name.and.p%prog%only_rename_symbols(:n,u)==0)
            else
                imported=any(p%prog%only_names(:p%prog%n_only(u),u)==name)
            end if
            if(imported)return
        end do
    end function
    integer function renamed_use_symbol(p,name) result(s)
        type(parser_t),intent(in)::p
        character(*),intent(in)::name
        integer::host,u,k,remote
        s=0
        if(in_standalone_external(p))return
        if(.not.allocated(p%prog%only_rename_symbols).and..not.allocated(p%prog%public_parameter_symbols))return
        host=p%scope
        if(host>0)then
            u=p%prog%procedures(host)%parent_procedure
            if(u>0)then
                if(standalone_external_procedure(p%prog%procedures(u)))return
            end if
            host=-p%prog%procedures(host)%module_id
        end if
        do u=1,p%prog%nu
            if(p%prog%use_scopes(u)/=host)cycle
            remote=0
            if(p%prog%use_only(u))then
                do k=1,p%prog%n_only(u)
                    if(p%prog%only_names(k,u)/=name)cycle
                    if(allocated(p%prog%only_rename_symbols))remote=p%prog%only_rename_symbols(k,u)
                    if(remote<0)exit
                    if(remote==0)remote=public_parameter_export(p%prog,p%prog%uses(u),name)
                    exit
                end do
            else
                remote=public_parameter_export(p%prog,p%prog%uses(u),name)
            end if
            if(remote<=0)cycle
            if(s/=0.and.s/=remote)then
                s=-1;return
            end if
            s=remote
        end do
    end function
    logical function imported_name(p,name) result(found)
        type(parser_t),intent(in)::p
        character(*),intent(in)::name
        integer::j,m
        found=renamed_use_symbol(p,name)/=0.or.use_generic_alias(p%prog,p%scope,name)/=0
        if(found)return
        do j=1,p%prog%ns
            m=-p%prog%symbols(j)%scope
            if(m<=0.or.p%prog%symbols(j)%name/=name.or..not.p%prog%symbols(j)%is_public) cycle
            if(imported(p,m,name)) found=.true.
        end do
        do j=1,p%prog%np
            m=p%prog%procedures(j)%module_id
            if(m<=0.or.p%prog%procedures(j)%name/=name.or..not.p%prog%procedures(j)%is_public) cycle
            if(imported(p,m,name).or.procedure_facade_visible(p%prog,j,p%scope)) found=.true.
        end do
        do j=1,p%prog%nt
            m=p%prog%derived_types(j)%module_id
            if(p%prog%derived_types(j)%name/=name.or..not.p%prog%derived_types(j)%is_public) cycle
            if(imported(p,m,name)) found=.true.
        end do
        do j=1,p%prog%ng
            m=p%prog%generics(j)%module_id
            if(p%prog%generics(j)%name/=name.or..not.p%prog%generics(j)%is_public) cycle
            if(imported(p,m,name)) found=.true.
        end do
    end function
    integer function find_procedure(p,name,allow_public_export,allow_external) result(f)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::name
        logical,intent(in),optional::allow_public_export,allow_external
        integer::j,m,host
        logical::visible,main_visible,reexport,external
        f=0; host=0;main_visible=p%scope==0;reexport=.false.
        if(present(allow_public_export))reexport=allow_public_export
        external=.false.
        if(present(allow_external))external=allow_external.and.p%scope>=0
        if(p%scope>0)then
            j=scoped_vector_interface_name(p%prog,p%scope,name)
            if(j>0)then
                f=scoped_vector_interface_target(p%prog,j)
                if(f==0)call error(p,'Scoped array-valued FUNCTION lacks a matching bundled implementation')
                return
            end if
            j=scoped_jacobian_name(p%prog,p%scope,name)
            if(j>0)then
                f=scoped_jacobian_target(p%prog,j)
                if(f==0)call error(p,'Scoped explicit SUBROUTINE interface lacks a matching bundled implementation')
                return
            end if
            if(in_standalone_external(p))reexport=.false.
            f=standalone_local_procedure(p%prog,p%scope,name)
            if(f<0)then
                call error(p,'Ambiguous or conflicting procedure USE-associated name: '//name)
                f=0
                return
            end if
            if(f>0)return
            if(standalone_local_generic(p%prog,p%scope,name)/=0)return
            if(standalone_bare_interface_name(p%prog,p%scope,name))then
                call error(p,'No supported bundled implementation for bare USE module INTERFACE: '//name);return
            end if
            f=host_external_local_procedure(p%prog,p%scope,name)
            if(f>0)return
        end if
        if(p%scope>0)main_visible=p%prog%procedures(p%scope)%main_host
        if(main_visible)then
            do j=1,p%prog%np
                if(.not.p%prog%procedures(j)%main_host.or.p%prog%procedures(j)%name/=name)cycle
                f=j;return
            end do
        end if
        if(p%scope>0) then
            host=p%scope
            if(p%prog%procedures(p%scope)%parent_procedure>0)then
                host=p%prog%procedures(p%scope)%parent_procedure
                if(standalone_external_procedure(p%prog%procedures(host)))reexport=.false.
            end if
            do j=1,p%prog%np
                if(p%prog%procedures(j)%parent_procedure/=host.or.p%prog%procedures(j)%name/=name) cycle
                f=j;return
            end do
        end if
        host=0
        if(p%scope>0) host=p%prog%procedures(p%scope)%module_id
        if(p%scope<0) host=-p%scope
        do j=1,p%prog%np
            if(p%prog%procedures(j)%name/=name.or.p%prog%procedures(j)%parent_procedure/=0.or. &
               p%prog%procedures(j)%main_host) cycle
            if(standalone_external_procedure(p%prog%procedures(j)))cycle
            m=p%prog%procedures(j)%module_id
            if(host>0) then
                visible=m==host
                if(.not.visible) visible=p%prog%procedures(j)%is_public.and.imported(p,m,name)
            else
                visible=m==0
                if(m>0) visible=p%prog%procedures(j)%is_public.and.imported(p,m,name)
            end if
            if(.not.visible.and.reexport)visible=procedure_facade_visible(p%prog,j,p%scope)
            if(.not.visible) cycle
            if(f/=0) then
                call error(p,'Ambiguous USE-associated procedure: '//name); return
            end if
            f=j
        end do
        if(in_standalone_external(p).and.allocated(p%prog%module_external_interfaces))then
            do j=1,p%prog%nu
                if(p%prog%use_scopes(j)/=p%scope.or..not.p%prog%use_only(j))cycle
                if(.not.any(p%prog%only_names(:p%prog%n_only(j),j)==name))cycle
                m=p%prog%uses(j)
                if(module_external_generic_slot(p%prog,m,name)==0)cycle
                call error(p,'No supported bundled implementation for external generic INTERFACE: '//name);return
            end do
        end if
        if(p%scope/=0.and.allocated(p%prog%module_external_interfaces))then
            do m=1,p%prog%nm
                if(module_external_generic_slot(p%prog,m,name)==0)cycle
                if(m/=host)then
                    if(p%prog%module_private(m).or..not.imported(p,m,name))cycle
                end if
                call error(p,'No supported bundled implementation for external generic INTERFACE: '//name);return
            end do
        end if
        if(p%scope==0.or.in_standalone_external(p).or.host_external_complex_caller(p%prog,p%scope,name))then
            j=external_interface_in_scope(p%prog,p%scope,name)
            if(p%scope==0.and.j==0.and.module_external_main_import(p%prog,name,generic=.true.)/=0)then
                call error(p,'No supported bundled implementation for external generic INTERFACE: '//name);return
            end if
            if(j<0)then
                call error(p,'Ambiguous bundled module INTERFACE name: '//name);return
            end if
            if(j>0)then
                if(f/=0)then
                    call error(p,'Ambiguous bundled module INTERFACE name: '//name);return
                end if
                f=p%prog%module_external_interfaces(j)%target
                if(f==0)call error(p,'No supported bundled implementation for module INTERFACE: '//name)
                return
            end if
        end if
        if(f/=0.or..not.external)return
        do j=1,p%prog%np
            if(p%prog%procedures(j)%name/=name.or..not.standalone_external_procedure(p%prog%procedures(j)))cycle
            if(p%scope>0.and..not.in_standalone_external(p))then
                if(.not.explicit_external_square_pair(p%prog,j).and. &
                   .not.explicit_external_mixed_solve(p%prog,j))cycle
            end if
            f=j;return
        end do
    end function
    ! Parse actuals in source order, then associate names with declared slots.
    ! The runtime representation is dummy-ordered, with zero for omitted OPTIONAL
    ! actuals. The adapter repeats association independently from FortFront's AST.
    recursive subroutine actual_arguments(p,e,name,passed_object,allow_main_matrix)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        character(*),intent(in)::name
        integer,intent(in),optional::passed_object
        logical,intent(in),optional::allow_main_matrix
        character(63)::keywords(max_procedure_arguments),formals(max_procedure_arguments),keyword
        integer::actuals(max_procedure_arguments),slots(max_procedure_arguments),n,nformal,j,k,a,required,callback_dummy
        logical::saw_keyword,reduction,main_matrix,objective_keyword
        integer::scalar_row
        main_matrix=.false.;scalar_row=0
        if(e%symbol>0.and.e%generic_id==0.and.p%scope==0.and.p%lexical_block==0.and..not.present(passed_object)) &
            scalar_row=scalar_writer_keyword_interface(p%prog,e%symbol)
        if(present(allow_main_matrix))main_matrix=allow_main_matrix.and..not.present(passed_object)
        keywords='';formals='';actuals=0;slots=0;n=0;saw_keyword=.false.
        if(present(passed_object)) then
            n=1;actuals(1)=passed_object
        end if
        allocate(e%args(0))
        if(p%tokens(p%p)%kind/=tk_op.or.peek(p)/=')') then
            do while(p%diag%code==0)
                if(n==max_procedure_arguments) then
                    call error(p,'Procedure argument limit exceeded (128)'); return
                end if
                keyword=''
                if(p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text=='=') then
                    if(peek(p)=='size'.and.(e%symbol>0.or.e%generic_id>0))then
                        keyword='size';p%p=p%p+1
                    else if(name=='associated'.and.e%symbol==0.and.peek(p)=='pointer') then
                        keyword='pointer';p%p=p%p+1
                    else if((((name=='ishftc'.or.name=='random_seed').and.peek(p)=='size').or.((name=='ibits'.or.name=='mvbits').and.peek(p)=='len')).and.e%symbol==0)then
                        keyword=peek(p);p%p=p%p+1
                    else
                        call read_name(p,keyword)
                    end if
                    call expect(p,'='); saw_keyword=.true.
                else if(saw_keyword) then
                    call error(p,'Positional argument cannot follow a keyword argument'); return
                end if
                a=0;callback_dummy=0
                if(e%symbol>0.and.e%generic_id==0.and..not.present(passed_object))then
                    associate(def=>p%prog%procedures(e%symbol))
                    if(allocated(def%args))then
                        k=n+1
                        if(keyword/='')then
                            do k=1,size(def%args)
                                if(scalar_row>0)then
                                    if(p%prog%module_external_interfaces(scalar_row)%names(k)==keyword)exit
                                else
                                    if(p%prog%symbols(def%args(k))%name==keyword)exit
                                end if
                            end do
                        end if
                        if(k<=size(def%args))then
                            if(valid_callback_dummy(p%prog,def%args(k)))callback_dummy=def%args(k)
                        end if
                    end if
                    end associate
                end if
                if(callback_dummy/=0)then
                    if(.not.main_matrix.and..not.rank1_callback_function_profile(p%prog,e%symbol).and. &
                       scalar_writer_callback_slot(p%prog,e%symbol)==0.and..not.quad_driver_formals(p%prog,e%symbol))then
                        call error(p,'Callback actual requires a direct ordinary CALL or a checked vector FUNCTION');return
                    end if
                    a=callback_actual_argument(p,callback_dummy)
                else
                    if(main_matrix)a=main_matrix_call_argument(p)
                    if(a==0)a=expression(p,0)
                end if
                if(p%diag%code/=0) return
                n=n+1;actuals(n)=a;keywords(n)=keyword
                if(.not.take(p,',')) exit
            end do
        end if
        call expect(p,')')
        if(p%diag%code/=0) return
        if(e%symbol==0.and.e%generic_id==0.and.n>16) then
            call error(p,'Procedure argument limit exceeded (16)'); return
        end if
        if(saw_keyword.and.e%symbol>0)then
            if(standalone_external_procedure(p%prog%procedures(e%symbol)))then
                k=0
                if(p%lexical_block==0)k=external_interface_in_scope(p%prog,p%scope,name)
                objective_keyword=.false.
                if(k<=0.and.p%scope==0.and.p%lexical_block==0.and..not.present(passed_object))then
                    j=main_weighted_callback_target(p%prog,e%symbol)
                    if(j>0)objective_keyword=p%prog%main_external_interfaces(j)%rank1_signature%n==1
                end if
                if(k<=0.and..not.objective_keyword)then
                    if(main_external_interface_target(p%prog,e%symbol)>0)then
                        call error(p,'Keyword calls are not enabled for bounded standalone interfaces')
                    else
                        call error(p,'External keyword call requires an explicit interface')
                    end if
                    return
                end if
                if(k>0)then
                    if(p%prog%module_external_interfaces(k)%target/=e%symbol)then
                        call error(p,'External keyword call does not match the imported module INTERFACE');return
                    end if
                end if
            end if
        end if
        e%args=actuals(:n)
        if(e%generic_id>0) then
            call select_generic(p,e,actuals(:n),keywords(:n))
            if(p%diag%code/=0.or.e%symbol>0.or.e%kind==ex_user_call) return
            ! An unmatched intrinsic extension continues into intrinsic keyword
            ! association; never reinterpret its source arguments as dummies.
        end if
        if(.not.saw_keyword.and.e%symbol==0.and.name/='cmplx'.and.name/='getcwd'.and.name/='get_command_argument'.and.name/='system_clock'.and.name/='date_and_time'.and.name/='random_seed'.and.name/='get_environment_variable'.and.name/='reshape'.and.name/='cshift'.and.name/='eoshift'.and..not.is_bounds_inquiry(name).and..not.is_character_search_intrinsic(name).and..not.is_location_reduction(name)) then
            if((name=='selected_real_kind'.or.is_logical_reduction(name)).and.e%symbol==0) then
                if(n>3) then
                    if(is_logical_reduction(name)) then
                        call error(p,'Logical reduction accepts at most MASK, DIM and KIND');return
                    end if
                    call error(p,'SELECTED_REAL_KIND accepts at most P, R and RADIX');return
                end if
                e%intrinsic_mask=2**n-1
            end if
            return
        end if
        reduction=.false.;nformal=0;required=0
        if(e%symbol>0) then
            nformal=size(p%prog%procedures(e%symbol)%args);required=0
            do j=1,nformal
                formals(j)=p%prog%symbols(p%prog%procedures(e%symbol)%args(j))%name
            end do
            if(scalar_row>0)formals(:nformal)=p%prog%module_external_interfaces(scalar_row)%names(:nformal)
            if(p%scope==0.and.p%lexical_block==0.and.nformal==1.and..not.present(passed_object))then
                k=main_weighted_callback_target(p%prog,e%symbol)
                if(k>0)then
                    if(p%prog%main_external_interfaces(k)%rank1_signature%n==1) &
                        formals(1)=p%prog%main_external_interfaces(k)%rank1_signature%names(1)
                end if
            end if
        else
            select case(name)
            case('cmplx')
                nformal=3;required=1;formals(:3)=[character(63)::'x','y','kind']
            case('aimag','conjg')
                nformal=1;required=1;formals(1)='z'
            case('ieee_is_finite')
                nformal=1;required=1;formals(1)='x'
            case('abs')
                nformal=1;required=1;formals(1)='a'
            case('exp','log','sqrt')
                nformal=1;required=1;formals(1)='x'
            case('storage_size')
                nformal=2;required=1;formals(:2)=[character(63)::'a','kind']
            case('associated')
                nformal=2;required=1;formals(:2)=[character(63)::'pointer','target']
            case('get_environment_variable')
                nformal=5;required=1;formals(:5)=[character(63)::'name','value','length','status','trim_name']
            case('random_seed')
                nformal=3;required=0;formals(:3)=[character(63)::'size','put','get']
            case('date_and_time')
                nformal=4;required=0;formals(:4)=[character(63)::'date','time','zone','values']
            case('system_clock')
                nformal=3;required=0;formals(:3)=[character(63)::'count','count_rate','count_max']
            case('cpu_time')
                nformal=1;required=1;formals(1)='time'
            case('move_alloc')
                nformal=2;required=2;formals(:2)=[character(63)::'from','to']
            case('allocated')
                nformal=1;required=1;formals(1)='array'
            case('present')
                nformal=1;required=1;formals(1)='a'
            case('min','max')
                nformal=16;required=2
                do j=1,nformal
                    write(formals(j),'("a",i0)')j
                end do
            case('iand','ior','ieor','bge','bgt','ble','blt')
                nformal=2;required=2;formals(:2)=[character(63)::'i','j']
            case('not','bit_size','leadz','trailz','popcnt','poppar')
                nformal=1;required=1;formals(1)='i'
            case('maskl','maskr')
                nformal=2;required=1;formals(:2)=[character(63)::'i','kind']
            case('shiftr','shiftl','shifta','ishft')
                nformal=2;required=2;formals(:2)=[character(63)::'i','shift']
            case('dshiftl','dshiftr')
                nformal=3;required=3;formals(:3)=[character(63)::'i','j','shift']
            case('ishftc')
                nformal=3;required=2;formals(:3)=[character(63)::'i','shift','size']
            case('ibits')
                nformal=3;required=3;formals(:3)=[character(63)::'i','pos','len']
            case('btest','ibset','ibclr')
                nformal=2;required=2;formals(:2)=[character(63)::'i','pos']
            case('lge','lgt','lle','llt')
                nformal=2;required=2;formals(:2)=[character(63)::'string_a','string_b']
            case('index')
                nformal=4;required=2;formals(:4)=[character(63)::'string','substring','back','kind']
            case('scan','verify')
                nformal=4;required=2;formals(:4)=[character(63)::'string','set','back','kind']
            case('len_trim')
                nformal=2;required=1;formals(:2)=[character(63)::'string','kind']
            case('repeat')
                nformal=2;required=2;formals(:2)=[character(63)::'string','ncopies']
            case('trim','len','adjustl','adjustr')
                nformal=1;required=1;formals(1)='string'
            case('new_line')
                nformal=1;required=1;formals(1)='a'
            case('iachar','ichar')
                nformal=2;required=1;formals(:2)=[character(63)::'c','kind']
            case('set_exponent','scale')
                nformal=2;required=2;formals(:2)=[character(63)::'x','i']
            case('fraction','exponent')
                nformal=1;required=1;formals(1)='x'
            case('char','achar')
                nformal=2;required=1;formals(:2)=[character(63)::'i','kind']
            case('aint','anint')
                nformal=2;required=1;formals(:2)=[character(63)::'a','kind']
            case('atan','atan2','atanpi','atan2pi','atand','atan2d')
                nformal=2;required=2;formals(:2)=[character(63)::'y','x']
                if((name=='atan'.or.name=='atanpi'.or.name=='atand').and.n==1) then
                    nformal=1;required=1;formals(1)='x'
                end if
            case('sinpi','cospi','asinpi','acospi','acosd','asind','sind','cosd','rrspacing','asin','acos','asinh','acosh')
                nformal=1;required=1;formals(1)='x'
            case('logical')
                nformal=2;required=1;formals(:2)=[character(63)::'l','kind']
            case('real','int','nint','floor','ceiling')
                nformal=2;required=1;formals(:2)=[character(63)::'a','kind']
            case('selected_real_kind')
                nformal=3;required=0;formals(:3)=[character(63)::'p','r','radix']
            case('selected_char_kind')
                nformal=1;required=1;formals(1)='name'
            case('selected_int_kind')
                nformal=1;required=1;formals(1)='r'
            case('nearest')
                nformal=2;required=2;formals(:2)=[character(63)::'x','s']
            case('dim','dprod')
                nformal=2;required=2;formals(:2)=[character(63)::'x','y']
            case('tand')
                nformal=1;required=1;formals(1)='x'
            case('bessel_jn','bessel_yn')
                nformal=2;required=2;formals(:2)=[character(63)::'n','x']
            case('sign')
                nformal=2;required=2;formals(:2)=[character(63)::'a','b']
            case('kind','digits','epsilon','radix','tiny','huge','minexponent','maxexponent','precision','range','isnan','erfc_scaled','erf','bessel_j0','bessel_j1','bessel_y0','bessel_y1','sinh','cosh','tanh','sin','cos','tan','log10','atanh','gamma','log_gamma','spacing')
                nformal=1;required=1;formals(1)='x'
            case('getcwd')
                nformal=2;required=1;formals(:2)=[character(63)::'count','status']
            case('get_command_argument')
                nformal=4;required=1;formals(:4)=[character(63)::'number','value','length','status']
            case('mvbits')
                nformal=5;required=5;formals(:5)=[character(63)::'from','frompos','len','to','topos']
            case('random_init')
                nformal=2;required=2;formals(:2)=[character(63)::'repeatable','image_distinct']
            case('random_number')
                nformal=1;required=1;formals(1)='harvest'
            case('all','any','count','parity')
                nformal=2;required=1;formals(:2)=[character(63)::'mask','dim']
                if(name=='count') then
                    nformal=3;formals(3)='kind'
                end if
            case('merge')
                nformal=3;required=3;formals(:3)=[character(63)::'tsource','fsource','mask']
            case('dble')
                nformal=1;required=1;formals(1)='a'
            case('findloc')
                nformal=6;required=2;formals(:6)=[character(63)::'array','value','dim','mask','kind','back']
            case('minloc','maxloc')
                nformal=5;required=1;formals(:5)=[character(63)::'array','dim','mask','kind','back']
            case('sum','product','minval','maxval','iall','iany','iparity')
                nformal=3;required=1;reduction=.true.
                formals(:3)=[character(63)::'array','dim','mask']
            case('transpose')
                nformal=1;required=1;formals(1)='matrix'
            case('norm2')
                nformal=2;required=1;formals(:2)=[character(63)::'x','dim']
            case('shape')
                nformal=2;required=1;formals(:2)=[character(63)::'source','kind']
            case('lbound','ubound')
                nformal=3;required=1;formals(:3)=[character(63)::'array','dim','kind']
            case('size')
                nformal=2;required=1
                formals(:2)=[character(63)::'array','dim']
            case('eoshift')
                nformal=4;required=2;formals(:4)=[character(63)::'array','shift','boundary','dim']
            case('cshift')
                nformal=3;required=2;formals(:3)=[character(63)::'array','shift','dim']
            case('pack')
                nformal=3;required=2;formals(:3)=[character(63)::'array','mask','vector']
            case('unpack')
                nformal=3;required=3;formals(:3)=[character(63)::'vector','mask','field']
            case('dot_product')
                nformal=2;required=2
                formals(:2)=[character(63)::'vector_a','vector_b']
            case('spread')
                nformal=3;required=3;formals(:3)=[character(63)::'source','dim','ncopies']
            case('reshape')
                nformal=4;required=2;formals(:4)=[character(63)::'source','shape','pad','order']
            case('matmul')
                nformal=2;required=2
                formals(:2)=[character(63)::'matrix_a','matrix_b']
            case default
                call error(p,'Keyword arguments are unsupported for intrinsic: '//name);return
            end select
        end if
        do j=1,n
            k=j
            ! Associate a positional second LOGICAL argument with MASK.
            if(is_location_reduction(name).and.e%symbol==0.and.j>=required+1) then
                if(len_trim(keywords(required+1))==0) then
                    if(p%prog%expressions(actuals(required+1))%typ==ty_logical) then
                        if(j>required+1.and.len_trim(keywords(j))==0) then
                            call error(p,'Location intrinsics without DIM require keyword KIND/BACK');return
                        end if
                        k=j+1
                    end if
                end if
            end if
            if(len_trim(keywords(j))>0) then
                do k=1,nformal
                    if(formals(k)==keywords(j)) exit
                end do
            end if
            if(k>nformal) then
                call error(p,'Unknown keyword or excess actual argument: '//trim(keywords(j)));return
            end if
            if(slots(k)/=0) then
                call error(p,'Repeated actual argument for '//trim(formals(k)));return
            end if
            slots(k)=actuals(j)
        end do
        if(any(slots(:required)==0)) then
            call error(p,'Missing required actual argument');return
        end if
        if(reduction) then
            ! A named DIM cannot silently select the positional MASK overload.
            if(slots(2)/=0) then
                if(p%prog%expressions(slots(2))%typ/=ty_integer.or. &
                   p%prog%expressions(slots(2))%rank/=0) then
                    call error(p,'Reduction DIM must be a scalar INTEGER');return
                end if
            end if
            if(slots(3)/=0) then
                if(p%prog%expressions(slots(3))%typ/=ty_logical) then
                    call error(p,'Reduction MASK must be LOGICAL');return
                end if
            end if
        end if
        if(e%symbol>0) then
            do j=1,nformal
                if(slots(j)/=0) cycle
                if(.not.p%prog%symbols(p%prog%procedures(e%symbol)%args(j))%is_optional) then
                    call error(p,'Missing required actual argument: '//trim(formals(j)));return
                end if
            end do
            e%args=slots(:nformal)
        else if(name=='getcwd'.or.name=='get_command_argument'.or.name=='system_clock'.or.name=='date_and_time'.or.name=='random_seed'.or.name=='get_environment_variable') then
            e%args=slots(:nformal)
        else
            e%args=pack(slots(:nformal),slots(:nformal)/=0)
        end if
        if((name=='cmplx'.or.name=='selected_real_kind'.or.is_logical_reduction(name).or.name=='reshape'.or.name=='cshift'.or.name=='eoshift'.or.is_bounds_inquiry(name).or.is_character_search_intrinsic(name).or.is_location_reduction(name)).and.e%symbol==0) then
            e%intrinsic_mask=0
            do j=1,nformal
                if(slots(j)/=0) e%intrinsic_mask=ibset(e%intrinsic_mask,j-1)
            end do
        end if
    end subroutine
    integer function main_matrix_call_argument(p) result(root)
        type(parser_t),intent(inout)::p
        integer::s
        logical::section
        type(expr_t)::e
        root=0
        if(p%scope<1.or.p%scope>p%prog%np)return
        if(.not.p%prog%procedures(p%scope)%main_host.or.p%p>=p%n)return
        if(p%tokens(p%p)%kind/=tk_name)return
        section=p%tokens(p%p+1)%text=='('
        if(.not.section.and.p%tokens(p%p+1)%text/=','.and.p%tokens(p%p+1)%text/=')')return
        ! A local or USE-visible declaration is handled through the ordinary
        ! expression path. No general host or name lookup gets new access.
        if(find_symbol(p,peek(p))/=0.or.p%diag%code/=0)return
        do s=1,p%prog%ns
            if(p%prog%symbols(s)%scope/=0.or.p%prog%symbols(s)%name/=peek(p))cycle
            if(section)then
                if(.not.valid_main_host_matrix_symbol(p%prog,s,p%scope,p%lexical_block,section=.true.))cycle
                p%p=p%p+2
                root=array_subscript(p,s,main_matrix_actual=.true.)
                if(p%diag%code/=0)return
                if(root<=0)then
                    call error(p,'MAIN-host readonly array actual requires a full section (:,i) or (:,i,:)');return
                end if
                if(.not.valid_main_host_matrix_section(p%prog,root).or.(peek(p)/=','.and.peek(p)/=')'))then
                    call error(p,'MAIN-host readonly array actual requires a full section (:,i) or (:,i,:)');return
                end if
                return
            end if
            if(.not.valid_main_host_matrix_symbol(p%prog,s,p%scope,p%lexical_block).and. &
               .not.valid_main_host_flat_record_symbol(p%prog,s,p%scope,p%lexical_block))cycle
            call set_variable_expr(p,s,e)
            e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
            root=add_expr(p,e,main_matrix_actual=.true.)
            if(root>0)p%p=p%p+1
            return
        end do
    end function

    subroutine user_call_type(p,e,subroutine_call,source_call)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        logical,intent(in),optional::subroutine_call
        type(instruction_t),intent(in),optional::source_call
        integer::j,s,f,a,v,pointer_slot
        logical::sub,main_writable,component_elemental,workspace_sequence,nested_elemental_relation,own_saved_out
        if(p%diag%code/=0) return
        sub=.false.; if(present(subroutine_call)) sub=subroutine_call
        f=e%symbol
        if(p%prog%procedures(f)%is_subroutine.neqv.sub) then
            call error(p,'CALL requires a SUBROUTINE; expressions require a FUNCTION'); return
        end if
        if(size(e%args)/=size(p%prog%procedures(f)%args)) then
            call error(p,'Procedure requires exactly its declared arguments'); return
        end if
        if(p%scope>0) then
            if(p%prog%procedures(p%scope)%is_simple.and..not.p%prog%procedures(f)%is_simple) &
                call error(p,'SIMPLE procedure cannot invoke a procedure not designated SIMPLE')
            if(p%prog%procedures(p%scope)%is_pure.and..not.p%prog%procedures(f)%is_pure) &
                call error(p,'PURE procedure cannot invoke an impure procedure')
        end if
        component_elemental=.false.;pointer_slot=0;nested_elemental_relation=.false.
        if(.not.sub.and.size(e%args)==2.and.p%lexical_block==0.and. &
           all([e%generic_id,e%bound_type,e%bound_binding]==0))then
            nested_elemental_relation=nested_elemental_relation_operands(p%prog,e%op,f,p%scope,e%args)
        end if
        if(.not.sub.and.p%prog%procedures(f)%is_elemental.and.e%generic_id==0.and.e%bound_type==0.and. &
           e%bound_binding==0.and.len_trim(e%op)==0)then
            pointer_slot=pure_elemental_pointer_lane(p%prog,f,e%args,p%scope,p%lexical_block)
            do j=1,size(e%args)
                if(.not.component_array_actual(p%prog,e%args(j)))cycle
                component_elemental=pure_elemental_component_inputs(p%prog,f,e%args,p%scope,p%lexical_block)
                exit
            end do
        end if
        do j=1,size(e%args)
            s=p%prog%procedures(f)%args(j)
            if(valid_callback_dummy(p%prog,s))then
                if((sub.and..not.present(source_call)).or.(.not.sub.and..not.rank1_callback_function_profile(p%prog,f).and. &
                   scalar_writer_callback_slot(p%prog,f)==0.and..not.quad_driver_formals(p%prog,f)).or. &
                   .not.valid_callback_reference(p%prog,e%args(j),s,p%scope,p%lexical_block,check_body=.false.))then
                    call error(p,'Required callback actual must match the exact scalar REAL interface');return
                end if
                cycle
            end if
            if(valid_selected_nested_scalar_value(p%prog,e%args(j)))then
                if(.not.valid_selected_nested_scalar_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'Selected nested scalar requires a matching required readonly function dummy');return
                end if
                cycle
            end if
            if(valid_required_nested_record_dummy(p%prog,s))then
                if(nested_elemental_relation)then
                    call merge_shape(p,e,e%args(j))
                    if(p%diag%code/=0)return
                    cycle
                end if
                if(.not.valid_required_nested_record_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'Required nested record input needs a bare same-frame matching scalar actual');return
                end if
                cycle
            end if
            if(valid_optional_owning_scalar_dummy(p%prog,s).or.valid_optional_owning_scalar_ref(p%prog,e%args(j)))then
                if(.not.valid_optional_owning_scalar_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'Optional owning scalar record requires a bare private same-type readonly actual');return
                end if
                cycle
            end if
            if(valid_optional_nested_record_dummy(p%prog,s))then
                if(.not.valid_optional_nested_record_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'Optional nested record input requires an omitted slot or a bare matching private scalar or optional input');return
                end if
                cycle
            end if
            if(required_real_pointer_dummy(p%prog,s))then
                if(.not.sub.or..not.present(source_call).or.p%lexical_block/=0.or. &
                   any([e%generic_id,e%bound_type,e%bound_binding]/=0).or. &
                   .not.required_real_pointer_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'Owned REAL POINTER requires a direct MAIN CALL with bare private POINTER actuals');return
                end if
                cycle
            end if
            if(valid_optional_owned_integer_pointer_dummy(p%prog,s))then
                if(.not.sub.or..not.present(source_call).or.p%lexical_block/=0.or. &
                   any([e%generic_id,e%bound_type,e%bound_binding]/=0).or..not.valid_main_fresh_integer_pointer_actual(p%prog,e%args(j),s,p%scope))then
                    call error(p,'OPTIONAL owned INTEGER POINTER requires a direct MAIN CALL and a bare private POINTER');return
                end if
                cycle
            end if
            if(e%args(j)==0) then
                if(.not.p%prog%symbols(s)%is_optional) call error(p,'Missing required actual argument')
                cycle
            end if
            workspace_sequence=.false.
            if(sub.and.present(source_call).and.e%generic_id==0.and.e%bound_type==0.and.e%bound_binding==0) &
                workspace_sequence=valid_workspace_sequence_actual(p%prog,e%args(j),s,p%scope)
            if(.not.sub.and.column_read_actual(p%prog,e%args(j),s,p%scope)) &
                workspace_sequence=column_read_call(p%prog,f,e%args,p%scope)
            if((.not.p%prog%procedures(f)%is_elemental.and..not.workspace_sequence.and. &
                .not.function_sequence_actual(p%prog,e,j).and.p%prog%expressions(e%args(j))%rank/=p%prog%symbols(s)%rank).or. &
                p%prog%expressions(e%args(j))%typ/=p%prog%symbols(s)%typ) then
                call error(p,'Procedure argument type or rank does not match its dummy declaration'); return
            end if
            a=e%args(j);v=p%prog%expressions(a)%symbol
            if(valid_intentless_assumed_shape_dummy(p%prog,s))then
                if(.not.workspace_sequence.or.p%lexical_block/=0)then
                    call error(p,'Omitted INTENT assumed shape requires a direct CALL and a matching bare private fixed array')
                    return
                end if
            end if
            if(assumed_size_data_intent(p%prog%symbols(s))>=2.and. &
               (valid_saved_fixed_vector(p%prog,v).or.valid_saved_fixed_matrix(p%prog,v)))then
                if(.not.sub.or..not.present(source_call))then
                    call error(p,'Saved vector cannot be a writable procedure actual');return
                end if
                if(.not.valid_saved_data_out_slot(p%prog,source_call,j))then
                    call error(p,'Saved vector cannot be a writable procedure actual');return
                end if
            end if
            if(valid_main_host_flat_record_root(p%prog,a,p%scope))then
                if(.not.sub.or..not.present(source_call))then
                    call error(p,'MAIN flat record requires a checked direct CALL slot');return
                end if
                if(.not.valid_main_host_flat_record_call(p%prog,source_call,j))then
                    call error(p,'MAIN flat record requires matching read-only or optional OUT CALL association');return
                end if
                cycle
            end if
            if(valid_main_host_char_element(p%prog,a))then
                if(.not.valid_main_host_char_actual(p%prog,a,s,p%scope))then
                    call error(p,'MAIN-host CHARACTER element requires a required scalar INTENT(IN) value dummy');return
                end if
            end if
            if(valid_optional_flat_record_out_dummy(p%prog,s))then
                if(.not.valid_optional_flat_record_out_actual(p%prog,a,s,p%scope))then
                    call error(p,'Optional record INTENT(OUT) actual requires a bare matching private record or vector');return
                end if
                cycle
            end if
            if(valid_mixed_packed_outer_dummy(p%prog,s))then
                if(.not.valid_mixed_packed_outer_actual(p%prog,a,s,p%scope))then
                    call error(p,'Read-only mixed record owner requires a bare matching private scalar actual');return
                end if
                cycle
            end if
            if(valid_readonly_owned_target_dummy(p%prog,s))then
                if(.not.valid_readonly_owned_target_actual(p%prog,a,s,p%scope))then
                    call error(p,'Owning record TARGET actual requires a bare matching private scalar or read-only dummy');return
                end if
                cycle
            end if
            if(p%prog%expressions(a)%kind==ex_element)then
                if(valid_readonly_owned_view_variable(p%prog,v,p%scope))then
                    if(.not.valid_readonly_owned_view_scalar_actual(p%prog,a,s,p%scope))then
                        call error(p,'Record view element requires a bare selected scalar and matching required TYPE INTENT(IN)');return
                    end if
                    cycle
                end if
            end if
            if(valid_series_view_ref(p%prog,a))then
                if(valid_series_view_out_actual(p%prog,a,s,p%scope).and.present(source_call))then
                    if(valid_series_view_out_call(p%prog,source_call,j))cycle
                end if
                if(.not.valid_series_view_actual(p%prog,a,s,p%scope))then
                    call error(p,'Scalar record POINTER view requires a matching read-only pure function dummy');return
                end if
                cycle
            end if
            if(valid_selected_record_owner_scalar_actual(p%prog,a,s,p%scope,require_body=.false.))cycle
            if(valid_compound_owning_vector_element(p%prog,a))then
                if(.not.sub.or..not.present(source_call).or. &
                   .not.valid_compound_owning_scalar_actual(p%prog,a,s,p%scope))then
                    call error(p,'Selected compound record requires a required readonly scalar CALL dummy');return
                end if
                cycle
            end if
            if(valid_selected_owning_inout_actual(p%prog,a,s,p%scope).and.sub.and.present(source_call))then
                if(all([source_call%generic_id,source_call%bound_type,source_call%bound_binding]==0))cycle
            end if
            if(valid_intrinsic_owning_array_element(p%prog,a))then
                if(.not.valid_intrinsic_owning_scalar_actual(p%prog,a,s,p%scope))then
                    call error(p,'Selected owning record actual requires a bare element and matching required scalar TYPE INTENT(IN)');return
                end if
                cycle
            end if
            if(p%prog%symbols(s)%assumed_size.and..not.workspace_sequence)then
                if(.not.valid_assumed_size_numeric_actual(p%prog,a,s,p%scope))then
                    call error(p,'Assumed-size actual requires a matching bare private whole rank-one array');return
                end if
            end if
            if(valid_mixed_record_inout_dummy(p%prog,s))then
                if(.not.valid_mixed_record_inout_actual(p%prog,a,s,p%scope))then
                    call error(p,'Mixed record vector INTENT(INOUT) requires a bare matching private local allocatable or explicit-shape vector')
                    return
                end if
            else if(valid_series_explicit_out_dummy(p%prog,s))then
                if(.not.valid_series_explicit_out_actual(p%prog,a,s,p%scope))then
                    call error(p,'Explicit-shape owning INTENT(OUT) requires a matching whole private allocatable');return
                end if
            else if(valid_required_plain_record_vector_out_dummy(p%prog,s))then
                if(.not.valid_required_plain_record_vector_out_actual(p%prog,a,s,p%scope))then
                    call error(p,'Required record vector INTENT(OUT) requires a whole matching private local allocatable');return
                end if
            else if(valid_flat_record_matrix_assumed_out_dummy(p%prog,s))then
                if(.not.valid_flat_record_matrix_assumed_out_actual(p%prog,a,s,p%scope))then
                    call error(p,'Assumed-shape record matrix INTENT(OUT) requires a whole matching private local allocatable');return
                end if
            else if(is_derived_type(p%prog%symbols(s)%typ).and. &
                    (p%prog%symbols(s)%assumed_shape.or.valid_explicit_flat_record_input(p%prog,s)).and. &
                    .not.valid_intrinsic_owning_writable_dummy(p%prog,s))then
                if(.not.valid_assumed_shape_record_actual(p%prog,a,s,p%scope))then
                    call error(p,'Assumed-shape record actual requires a whole owned allocatable, supported whole component or matching required read-only dummy');return
                end if
                ! The shared proof fixes exact nominal type and shape and
                ! establishes a required read-only association. Do not send a
                ! validated record component through the mutable actual lane.
                cycle
            end if
            if(valid_intrinsic_owning_writable_dummy(p%prog,s))then
                if(.not.valid_intrinsic_owning_writable_actual(p%prog,a,s,p%scope))then
                    call error(p,'Owning record vector INTENT(OUT/INOUT) requires a whole matching private local allocatable');return
                end if
            end if
            if(valid_flat_record_matrix_writable_dummy(p%prog,s))then
                if(.not.valid_flat_record_matrix_writable_actual(p%prog,a,s,p%scope))then
                    call error(p,'Record matrix INTENT(OUT/INOUT) actual requires a whole matching private local allocatable');return
                end if
            end if
            if(valid_structured_record_vector_out_dummy(p%prog,s))then
                if(.not.valid_structured_record_vector_out_actual(p%prog,a,s,p%scope))then
                    call error(p,'Structured record array INTENT(OUT) actual requires a whole matching private local allocatable');return
                end if
            end if
            if(.not.sub.and.size(e%args)==1)then
                if(e%generic_id>0)then
                    if(valid_compound_integer_generic_actual(p%prog,a,s,p%scope))then
                        if(p%prog%procedures(f)%module_id==p%prog%procedures(p%scope)%module_id)cycle
                    end if
                    if(p%bound_declaration_symbol>0.and.imported_compound_bound_generic(p%prog,e%generic_id,p%scope))then
                        if(valid_compound_integer_generic_actual(p%prog,a,s,p%scope,member=.false.))cycle
                    end if
                else
                    if(valid_compound_flat_result_actual(p%prog,a,s,p%scope))cycle
                end if
            end if
            if(type_has_record_array_components(p%prog,p%prog%expressions(a)%typ-ty_derived_base).and. &
               .not.valid_flat_wrapper_out_actual(p%prog,a,s,p%scope).and. &
               .not.valid_intrinsic_owning_writable_actual(p%prog,a,s,p%scope).and. &
               .not.valid_series_explicit_out_actual(p%prog,a,s,p%scope))then
                call error(p,'Whole records with record-array components cannot be passed to user procedures');return
            end if
            if(type_has_nested_scalar_components(p%prog,p%prog%expressions(a)%typ-ty_derived_base).and. &
               .not.valid_structured_record_vector_out_dummy(p%prog,s).and..not.valid_required_named_record_out_dummy(p%prog,s).and. &
               .not.valid_named_write_actual(p%prog,a,s,p%scope).and. &
               .not.valid_series_explicit_out_actual(p%prog,a,s,p%scope))then
                call error(p,'Whole records with nested scalar components cannot be passed to user procedures');return
            end if
            if(p%prog%expressions(a)%kind==ex_component_element)then
                if(.not.valid_component_element_actual(p%prog,a,s,p%scope))then
                    call error(p,'Array component element actual requires a matching required scalar dummy, a bounded selector and a definable owner for OUT/INOUT');return
                end if
                if(p%prog%symbols(s)%dummy_intent/=1)then
                    v=p%prog%expressions(p%prog%expressions(p%prog%expressions(a)%left)%left)%symbol
                    call check_module_write(p,v)
                    if(p%diag%code/=0)return
                end if
                ! The component proof checks the scalar type/kind and owns
                ! definability; a component is not a whole-symbol designator.
                cycle
            end if
            if(p%prog%expressions(a)%kind==ex_mixed_record_real_projection)then
                if(sub.or.p%prog%symbols(s)%dummy_intent/=1.or.p%prog%symbols(s)%is_optional.or. &
                   p%prog%symbols(s)%is_allocatable.or.p%prog%symbols(s)%is_pointer.or.p%prog%symbols(s)%is_target.or. &
                   (.not.p%prog%procedures(f)%is_elemental.and..not.p%prog%symbols(s)%assumed_shape))then
                    call error(p,'Projected record field actual requires a required ordinary read-only function dummy');return
                end if
            end if
            if(valid_owned_numeric_component_actual(p%prog,a,s,p%scope))then
                if(.not.sub.or..not.present(source_call).or.any([e%generic_id,e%bound_type,e%bound_binding]/=0))then
                    call error(p,'Writable owned component association requires a direct ordinary CALL');return
                end if
                if(p%prog%symbols(s)%dummy_intent>=2)then
                    v=p%prog%expressions(p%prog%expressions(a)%left)%symbol
                    call check_module_write(p,v)
                    if(p%diag%code/=0)return
                end if
                cycle
            end if
            if(component_array_actual(p%prog,a))then
                if(.not.component_elemental.and..not.valid_component_array_actual(p%prog,a,s,p%scope))then
                    call error(p,'Array component actual requires matching ordinary assumed-shape INTENT(IN) dummy');return
                end if
            end if
            if(p%prog%expressions(a)%kind==ex_gather_rows.and. &
               ((.not.p%prog%expressions(a)%parenthesized.and. &
                 .not.bare_gather_input(p%prog,a,s)).or.p%prog%symbols(s)%dummy_intent/=1)) then
                call error(p,'Parenthesize a gathered row value when passing it to a user procedure');return
            end if
            if(p%prog%symbols(s)%is_pointer) then
                if(valid_intentless_owned_record_pointer(p%prog,s))then
                    if(.not.sub.or..not.present(source_call).or.p%lexical_block/=0.or. &
                       any([e%generic_id,e%bound_type,e%bound_binding]/=0).or..not.valid_owned_record_pointer_actual(p%prog,a,s,p%scope))then
                        call error(p,'Owned record POINTER requires a whole matching private MAIN POINTER actual');return
                    end if
                    cycle
                end if
                if(p%prog%expressions(a)%kind/=ex_variable.or.p%prog%expressions(a)%parenthesized.or.v<1) then
                    call error(p,'POINTER dummy requires a whole POINTER actual');return
                end if
                if(.not.p%prog%symbols(v)%is_pointer) then
                    call error(p,'POINTER dummy requires POINTER actual attribute');return
                end if
            else if(v>0.and.(p%prog%expressions(a)%kind==ex_variable.or. &
                p%prog%expressions(a)%kind==ex_element.or.p%prog%expressions(a)%kind==ex_section)) then
                if(p%prog%symbols(v)%is_pointer.and..not.local_pointer_copy_actual(p,a,s).and. &
                   .not.valid_pointer_value_actual(p%prog,a,s,p%scope).and.j/=pointer_slot.and. &
                   .not.readonly_module_real_pointer_element(p%prog,a,s,p%scope).and. &
                   .not.readonly_owned_real_section_actual(p%prog,a,s,p%scope).and. &
                   .not.(e%generic_id>0.and.valid_local_complex_pointer_actual(p%prog,a,s,p%scope)).and. &
                   .not.valid_contained_main_row_actual(p%prog,a,s,p%scope)) then
                    call error(p,'Direct POINTER actual requires POINTER dummy');return
                end if
            end if
            if(p%prog%symbols(s)%is_allocatable) then
                a=e%args(j);v=p%prog%expressions(a)%symbol
                if(p%prog%expressions(a)%kind/=ex_variable.or.p%prog%expressions(a)%parenthesized.or.v<1) then
                    call error(p,'ALLOCATABLE dummy requires a whole allocatable variable actual');return
                end if
                if(.not.p%prog%symbols(v)%is_allocatable) then
                    call error(p,'ALLOCATABLE dummy requires an ALLOCATABLE actual');return
                end if
                if(is_derived_type(p%prog%symbols(s)%typ).and.p%prog%symbols(v)%scope/=p%scope) then
                    call error(p,'Derived ALLOCATABLE actual requires current-scope ownership');return
                end if
                if(p%prog%symbols(s)%deferred_character.neqv.p%prog%symbols(v)%deferred_character) then
                    call error(p,'ALLOCATABLE CHARACTER actual and dummy must agree on deferred length');return
                end if
            end if
            if(p%prog%procedures(f)%is_elemental) call merge_shape(p,e,e%args(j))
            ! Omitted-INTENT effects are classified after all bodies are
            ! parsed. Let the structurally matched third slot pass here;
            ! final verification independently proves the target read-only.
            if(j==2.and.sub.and.present(source_call).and.p%prog%expressions(a)%parenthesized)then
                if(valid_orth_product_call(p%prog,source_call,effects=.false.))cycle
            end if
            if(j==3.and.sub.and.present(source_call).and.p%prog%expressions(a)%parenthesized)then
                if(valid_legacy_mixed_nested_call(p%prog,source_call,require_effects=.false.))cycle
            end if
            if(workspace_sequence)then
                if(.not.sub.and.column_read_actual(p%prog,a,s,p%scope))cycle
                if(sub.and.column_update_input_actual(p%prog,a,s,p%scope))cycle
            end if
            if(assumed_size_data_intent(p%prog%symbols(s))/=1.and. &
               (.not.p%prog%symbols(s)%intentless_scalar.or.p%prog%symbols(s)%intentless_effect/=0)) then
                a=e%args(j); v=p%prog%expressions(a)%symbol
                if(p%prog%expressions(a)%parenthesized.or. &
                   (p%prog%expressions(a)%kind/=ex_variable.and. &
                    p%prog%expressions(a)%kind/=ex_element.and.p%prog%expressions(a)%kind/=ex_section)) then
                    call error(p,'Writable dummy requires a variable, element or section actual'); return
                end if
                if(v<1.or.v>p%prog%ns) then
                    call error(p,'Writable actual has no variable binding'); return
                end if
                if(p%prog%symbols(v)%dummy_intent==1.and.sub.and.present(source_call).and. &
                   p%prog%symbols(s)%intentless_effect==0)then
                    if(module_readonly_relay_actual(p%prog,source_call,j,require_proof=.false.))cycle
                end if
                if(p%prog%symbols(v)%is_parameter.or.p%prog%symbols(v)%dummy_intent==1) then
                    call error(p,'Writable actual cannot be a PARAMETER or INTENT(IN) dummy'); return
                end if
                ! A direct statement CALL can use the exact proved MAIN-host
                ! slot; function calls and all other writes keep the old gate.
                main_writable=.false.
                if(sub.and.present(source_call))then
                    if(main_host_writable_actual(p%prog,a,p%scope)) &
                        main_writable=valid_main_host_writable_call(p%prog,source_call,j) .or. &
                                      valid_main_host_out_column_call(p%prog,source_call,j)
                end if
                own_saved_out=.false.
                if(sub.and.present(source_call))own_saved_out=valid_saved_data_out_slot(p%prog,source_call,j)
                if(.not.main_writable)call check_module_write(p,v,allow_own_saved_assignment=own_saved_out)
                if(p%diag%code/=0) return
                if(any(p%active_do==v)) then
                    call error(p,'Writable actual cannot be an active DO variable'); return
                end if
            end if
            if(numeric(p%prog%symbols(s)%typ)) then
                if(p%prog%expressions(e%args(j))%real_kind/=p%prog%symbols(s)%real_kind) then
                    call error(p,'Procedure argument REAL kind does not match its dummy declaration'); return
                end if
            end if
        end do
        if(any(p%prog%symbols(p%prog%procedures(f)%args)%intentless_scalar))then
            if((sub.and..not.present(source_call)).or.p%lexical_block/=0.or. &
               any([e%generic_id,e%bound_type,e%bound_binding]/=0))then
                call error(p,'Scalar dummies without INTENT need a direct ordinary procedure reference');return
            end if
            if(all(p%prog%symbols(p%prog%procedures(f)%args)%intentless_effect/=0.or. &
                   .not.p%prog%symbols(p%prog%procedures(f)%args)%intentless_scalar))then
                if(.not.valid_intentless_scalar_call(p%prog,f,e%args,p%scope))then
                    call error(p,'Scalar dummies without INTENT require matching private nonaliased writable actuals');return
                end if
            end if
        end if
        if(any(p%prog%symbols(p%prog%procedures(f)%args)%assumed_size))then
            if(e%bound_type/=0.or.e%bound_binding/=0)then
                call error(p,'Assumed-size array actuals require an ordinary procedure call');return
            end if
            if(.not.valid_assumed_size_numeric_call(p%prog,f,e%args,p%scope))then
                call error(p,'Assumed-size array actual overlaps a writable argument');return
            end if
        end if
        if(sub)then
            if(flat_record_matrix_out_actual_conflict(p%prog,f,e%args))then
                call error(p,'Record array INTENT(OUT) actual conflicts with another actual argument');return
            end if
        end if
        if(sub.and.p%prog%procedures(f)%is_elemental.and.e%rank>0) then
            a=0
            do j=1,size(e%args)
                s=p%prog%procedures(f)%args(j)
                if(e%args(j)==0) cycle
                if(p%prog%symbols(s)%dummy_intent==1) cycle
                a=a+1
                if(p%prog%expressions(e%args(j))%rank/=e%rank) then
                    call error(p,'ELEMENTAL array CALL requires array actuals for all writable dummies'); return
                end if
            end do
            if(a==0) then
                if(.not.valid_input_only_elemental_vector_call(p%prog,f,e%args,p%scope,p%lexical_block))then
                    call error(p,'ELEMENTAL array CALL requires an OUT or INOUT dummy or a bounded IMPURE input-only vector CALL')
                    return
                end if
            end if
        end if
        if(.not.sub) then
            s=p%prog%procedures(f)%result_symbol
            e%typ=p%prog%symbols(s)%typ; e%real_kind=p%prog%symbols(s)%real_kind
            if(.not.p%prog%procedures(f)%is_elemental) then
                e%rank=p%prog%symbols(s)%rank
                ! The result descriptor belongs to the invocation, not the caller.
                if(e%rank>0) e%extent=-1_int64
                if(e%rank>=2) e%dims=-1_int64
            end if
        end if
    end subroutine
    subroutine validate_pointer_uses(p)
        type(parser_t),intent(inout)::p
        integer::i,j,t,f,children(12),matches
        do i=1,p%prog%ne
            associate(e=>p%prog%expressions(i))
            if(e%kind==ex_user_call.and.e%symbol>0.and.e%symbol<=p%prog%np)then
                f=e%symbol
                if(valid_numeric_pointer_result(p%prog,p%prog%procedures(f)%result_symbol,f))then
                    matches=0
                    do j=1,p%prog%nc
                        if(p%prog%code(j)%op/=op_pointer_assign.or.p%prog%code(j)%a/=i)cycle
                        if(valid_numeric_pointer_result_assignment(p%prog,p%prog%code(j)))matches=matches+1
                    end do
                    if(matches/=1)then
                        call error(p,'Pointer function result requires one direct validated pointer association');return
                    end if
                end if
            end if
            if(e%scope<=0) cycle
            if(e%kind==ex_element.or.e%kind==ex_section) then
                if(p%prog%symbols(e%symbol)%is_pointer.and. &
                   .not.local_pointer_value(p,e%symbol,e%scope).and. &
                    .not.valid_readonly_owned_view_element(p%prog,i).and. &
                   .not.(e%kind==ex_element.and.valid_owned_record_pointer_symbol(p%prog,e%symbol,e%scope)).and. &
                   .not.valid_owned_integer_pointer_element(p%prog,i).and..not.private_owned_real_section(p%prog,i,e%scope).and. &
                   .not.valid_numeric_resize_section(p%prog,i,e%scope)) then
                    call error(p,'Procedure POINTER pointee reads are unsupported');return
                end if
            end if
            children=[e%left,e%right,e%stride,e%left2,e%right2,e%stride2,e%left3,e%right3,e%stride3,e%third,0,0]
            do j=1,size(children)
                if(pointer_operand(p,children(j))) then
                    if(j==1.and.valid_series_view_component(p%prog,i))cycle
                    call error(p,'Procedure POINTER pointee reads are unsupported');return
                end if
            end do
            if(allocated(e%args)) then
                do j=1,size(e%args)
                    if(.not.pointer_operand(p,e%args(j))) cycle
                    if(valid_series_view_ref(p%prog,e%args(j)).and.e%kind==ex_user_call)then
                        f=e%symbol
                        if(f>=1.and.f<=p%prog%np)then
                            if(allocated(p%prog%procedures(f)%args))then
                                if(j<=size(p%prog%procedures(f)%args))then
                                    t=p%prog%procedures(f)%args(j)
                                    if(valid_series_view_actual(p%prog,e%args(j),t,e%scope))cycle
                                end if
                            end if
                        end if
                    end if
                    if(valid_contained_main_row_value(p%prog,e%args(j)))then
                        if(e%kind==ex_user_call.and.size(e%args)==1.and.j==1)then
                            f=e%symbol
                            if(f>=1.and.f<=p%prog%np)then
                                if(allocated(p%prog%procedures(f)%args))then
                                    if(size(p%prog%procedures(f)%args)==1)then
                                        t=p%prog%procedures(f)%args(1)
                                        if(valid_contained_main_row_actual(p%prog,e%args(1),t,e%scope))cycle
                                    end if
                                end if
                            end if
                        end if
                        call error(p,'Contained MAIN row requires a matching readonly function argument');return
                    end if
                    if(valid_owned_record_pointer_symbol(p%prog,p%prog%expressions(e%args(j))%symbol,e%scope).or. &
                       valid_optional_owned_integer_pointer_dummy(p%prog,p%prog%expressions(e%args(j))%symbol).or. &
                       valid_numeric_resize_dummy(p%prog,p%prog%expressions(e%args(j))%symbol,e%scope))then
                        if(e%kind==ex_call.and.j==1.and.(e%op=='size'.or.e%op=='lbound'.or.e%op=='ubound'))cycle
                    end if
                    if(valid_readonly_owned_view_ref(p%prog,e%args(j)))then
                        if(e%kind==ex_call.and.e%op=='size'.and.size(e%args)==1.and.j==1)cycle
                    else if(e%kind==ex_call.and.(e%op=='associated'.or.e%op=='present')) then
                        cycle
                    end if
                    call error(p,'Procedure POINTER value expression is unsupported');return
                end do
            end if
            end associate
        end do
        do i=1,p%prog%nc
            associate(ins=>p%prog%code(i))
            if(ins%scope<=0) cycle
            children=0;children(:5)=[ins%a,ins%b,ins%c,ins%d,ins%third]
            if(ins%op==op_open_read.or.ins%op==op_open_write)children(4)=0 ! NEWUNIT discriminator, not an expression
            if(ins%op==op_pointer_assign) children(1)=0
            if((ins%op==op_allocate.or.ins%op==op_deallocate).and.ins%target/=0)children(3:4)=0
            if(ins%op==op_next.or.ins%op==op_exit.or.ins%op==op_cycle) &
                    children(1)=0 ! owning construct instruction index, not an expression
                if(ins%op==op_exit.or.ins%op==op_cycle) children(4)=0 ! transfer kind discriminator
            if(ins%op==op_write_defined) children(:2)=0
            if(ins%op==op_where.or.ins%op==op_elsewhere)then
                ! Only A is a mask expression: B is the next arm's instruction,
                ! C is a form flag, and D is the owning WHERE instruction.
                children(2:4)=0
            end if
            do j=1,5
                if(pointer_operand(p,children(j))) then
                    call fail(p%diag,'Procedure POINTER pointee use is unsupported',ins%line,ins%column);return
                end if
            end do
            if(ins%op==op_assign) then
                if(p%prog%symbols(ins%symbol)%is_pointer.and. &
                    .not.local_pointer_value(p,ins%symbol,ins%scope).and. &
                   .not.(valid_owned_record_pointer_symbol(p%prog,ins%symbol,ins%scope).and.ins%component>0.and.ins%b>0).and. &
                   .not.valid_owned_pointer_element_store(p%prog,ins).and..not.valid_numeric_resize_copy(p%prog,ins).and. &
                   .not.valid_series_view_field_store(p%prog,ins)) then
                    call error(p,'Procedure POINTER pointee writes are unsupported');return
                end if
            end if
            if(allocated(ins%items)) then
                do j=1,size(ins%items)
                    if(.not.pointer_operand(p,ins%items(j))) cycle
                    if(valid_contained_main_row_output(p%prog,ins,j))cycle
                    if(valid_contained_main_row_value(p%prog,ins%items(j)))then
                        call error(p,'Contained MAIN row requires a direct formatted stdout item');return
                    end if
                    if(ins%op==op_call) then
                        f=ins%symbol;t=p%prog%procedures(f)%args(j)
                        if(p%prog%symbols(t)%is_pointer.or.valid_series_view_out_call(p%prog,ins,j))cycle
                    end if
                    call fail(p%diag,'Procedure POINTER pointee use is unsupported',ins%line,ins%column);return
                end do
            end if
            end associate
        end do
    end subroutine
    logical function pointer_operand(p,a) result(is_pointer)
        type(parser_t),intent(in)::p
        integer,intent(in)::a
        integer::s
        is_pointer=.false.
        if(a<1.or.a>p%prog%ne) return
        if(p%prog%expressions(a)%kind/=ex_variable) return
        s=p%prog%expressions(a)%symbol
        if(s>0.and.s<=p%prog%ns) is_pointer=p%prog%symbols(s)%is_pointer.and. &
            .not.local_pointer_value(p,s,p%prog%expressions(a)%scope)
    end function
    logical function local_pointer_value(p,s,scope) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::s,scope
        ok=.false.
        if(s<1.or.s>p%prog%ns.or.scope<1.or.scope>p%prog%np)return
        if(residual_objective_pointer(p%prog,scope)==s)then
            ok=.true.;return
        end if
        if(.not.p%prog%procedures(scope)%is_subroutine.or.p%prog%procedures(scope)%is_elemental)return
        if(valid_local_complex_pointer(p%prog,s,scope).or.module_integer_pointer_value_access(p%prog,s,scope).or. &
           module_real_pointer_value_access(p%prog,s,scope))then
            ok=.true.;return
        end if
        associate(v=>p%prog%symbols(s))
        ok=v%scope==scope.and.v%lexical_block==0.and.v%rank==1.and.v%is_pointer.and. &
           .not.v%is_dummy.and..not.v%is_saved.and..not.v%is_parameter.and. &
           .not.v%is_allocatable.and..not.v%is_optional.and..not.v%is_target.and. &
           .not.v%is_automatic.and..not.v%assumed_shape.and..not.v%is_class.and. &
           (((v%typ==ty_integer.or.v%typ==ty_real).and.(v%real_kind==4.or.v%real_kind==8)).or. &
            (v%typ==ty_logical.and.v%real_kind==4))
        end associate
    end function
    logical function local_automatic_pointer_target(p,s,t,scope) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::s,t,scope
        ok=.false.
        if(.not.local_pointer_value(p,s,scope).or.t<1.or.t>p%prog%ns)return
        associate(v=>p%prog%symbols(t))
        ok=v%scope==scope.and.v%lexical_block==0.and.v%rank==1.and.v%is_target.and.v%is_automatic.and. &
           .not.v%is_allocatable.and..not.v%is_dummy.and..not.v%is_optional.and..not.v%is_saved.and. &
           .not.v%is_pointer.and..not.v%is_parameter.and..not.v%assumed_shape.and..not.v%is_class
        end associate
    end function
    logical function local_pointer_copy_actual(p,a,dummy) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::a,dummy
        integer::owner
        ok=.false.
        if(a<1.or.a>p%prog%ne.or.dummy<1.or.dummy>p%prog%ns)return
        associate(x=>p%prog%expressions(a),d=>p%prog%symbols(dummy))
        if(x%kind/=ex_variable.or.x%parenthesized.or.x%rank/=1)return
        if(.not.local_pointer_value(p,x%symbol,x%scope).or.x%typ==ty_complex)return
        owner=d%scope
        if(owner<1.or.owner>p%prog%np)return
        if(.not.p%prog%procedures(owner)%is_subroutine.or.p%prog%procedures(owner)%is_elemental)return
        ok=d%is_dummy.and.d%dummy_intent==1.and.d%rank==1.and.d%assumed_shape.and. &
           .not.d%is_optional.and..not.d%is_allocatable.and..not.d%is_pointer.and..not.d%is_target.and. &
           .not.d%is_class.and.d%typ==x%typ.and.d%real_kind==x%real_kind
        end associate
    end function
    subroutine validate_calls(p)
        type(parser_t),intent(inout)::p
        integer::i,j,f,s,n,edge_count,edge,top,node,ios,host,ancestor,depth
        integer,allocatable::head(:),targets(:),next_edge(:),pending(:)
        logical::scoped_counters
        logical,allocatable::visited(:),external_effect(:),ordinary_data_effect(:),query_effect(:),random_init_effect(:),date_time_effect(:),environment_effect(:),stdout_effect(:),module_assignment_effect(:),external_read_effect(:),ordinary_read_chain(:),elemental_read_chain(:),external_close_effect(:),ordinary_close_chain(:),elemental_close_chain(:),external_open_effect(:),ordinary_open_chain(:),elemental_open_chain(:),resource_effect(:),ordinary_resource_chain(:),elemental_resource_chain(:),host_assignment_effect(:)
        logical,allocatable::own_save_effect(:),lexical_scratch_effect(:),argument_count_effect(:)
        do s=1,p%prog%ns
            p%scope=p%prog%symbols(s)%scope
            ! Supported generic interfaces are declared in modules, never in
            ! procedure scope. A procedure-local entity may hide those host
            ! names, but a module/main direct USE collision remains invalid.
            if(p%scope<=0)then
                f=find_generic(p,trim(p%prog%symbols(s)%name))
                if(f/=0)call error(p,'Local declaration conflicts with a visible generic interface')
            end if
            if(p%scope>0)then
                ! A procedure-local entity hides host-associated specific
                ! procedures. Its own name and directly contained procedures
                ! still belong to this scoping unit and cannot be redeclared.
                if(p%prog%symbols(s)%lexical_block==0)then
                    do f=1,p%prog%np
                        if(p%prog%procedures(f)%name/=p%prog%symbols(s)%name)cycle
                        if(f/=p%scope.and.p%prog%procedures(f)%parent_procedure/=p%scope)cycle
                        if(f==p%scope.and.p%prog%procedures(f)%result_symbol==s)cycle
                        call error(p,'Local declaration conflicts with a procedure in the same scope');exit
                    end do
                end if
            else
                ! Module and main-program declarations must still reject
                ! collisions with directly USE-associated procedure names.
                f=find_procedure(p,trim(p%prog%symbols(s)%name),allow_public_export=.true.)
                if(f/=0)call error(p,'Local declaration conflicts with a visible module function')
            end if
            if(p%diag%code/=0) return
        end do
        p%scope=0;n=p%prog%np
        ! A sparse adjacency list avoids a cap-sized stack matrix and cubic
        ! transitive closure. Each root traverses each reachable edge once.
        allocate(head(n),targets(p%prog%nc+p%prog%ne),next_edge(p%prog%nc+p%prog%ne), &
                 pending(n),visited(n),external_effect(n),ordinary_data_effect(n),query_effect(n),random_init_effect(n),date_time_effect(n),environment_effect(n),stdout_effect(n),module_assignment_effect(n),external_read_effect(n),ordinary_read_chain(n),elemental_read_chain(n),external_close_effect(n),ordinary_close_chain(n),elemental_close_chain(n),external_open_effect(n),ordinary_open_chain(n),elemental_open_chain(n),resource_effect(n),ordinary_resource_chain(n),elemental_resource_chain(n),host_assignment_effect(n),own_save_effect(n),lexical_scratch_effect(n),argument_count_effect(n),stat=ios)
        if(ios/=0) then
            call error(p,'Unable to allocate procedure graph storage');return
        end if
        own_save_effect=.false.;argument_count_effect=.false.
        lexical_scratch_effect=.false.
        head=0;edge_count=0;external_effect=.false.;ordinary_data_effect=.false.;query_effect=.false.;random_init_effect=.false.;date_time_effect=.false.;environment_effect=.false.;stdout_effect=.false.;module_assignment_effect=.false.;external_read_effect=.false.;ordinary_read_chain=.false.;elemental_read_chain=.false.;external_close_effect=.false.;ordinary_close_chain=.false.;elemental_close_chain=.false.;external_open_effect=.false.;ordinary_open_chain=.false.;elemental_open_chain=.false.;resource_effect=.false.;ordinary_resource_chain=.false.;elemental_resource_chain=.false.;host_assignment_effect=.false.
        do i=1,p%prog%nc
            f=p%prog%code(i)%scope
            if(p%prog%code(i)%op==op_assign)then
                j=p%prog%code(i)%c
                if(j>=1.and.j<=p%prog%ne)then
                    associate(selector=>p%prog%expressions(j))
                    if(selector%kind==ex_gather_rows.and.selector%rank==1.and.selector%typ/=ty_logical)then
                        s=selector%left
                        if(s>=1.and.s<=p%prog%ne)then
                            if(p%prog%expressions(s)%kind==ex_user_call)then
                                if(.not.valid_numeric_scatter(p%prog,p%prog%code(i)))then
                                    call fail(p%diag,'Numeric scatter selector function requires a detached side-effect-free INTEGER vector result', &
                                              p%prog%code(i)%line,p%prog%code(i)%column);return
                                end if
                            end if
                        end if
                    end if
                    end associate
                end if
            end if
            if(p%prog%code(i)%op==op_call.and.allocated(p%prog%code(i)%items)) then
                if(module_actual_conflict(p%prog,p%prog%code(i)%symbol,p%prog%code(i)%items)) then
                    call fail(p%diag,'Module actual also referenced through callee host/USE association is unsupported', &
                        p%prog%code(i)%line,p%prog%code(i)%column);return
                end if
            end if
            if(f<=0) cycle
            if(p%prog%code(i)%op==op_random_init.or.p%prog%code(i)%op==op_random_seed)random_init_effect(f)=.true.
            if(p%prog%code(i)%op==op_random_seed.and.allocated(p%prog%code(i)%items))then
                do j=1,3,2
                    s=p%prog%code(i)%items(j)
                    if(s==0)cycle
                    s=p%prog%expressions(s)%symbol
                    if(p%prog%symbols(s)%scope<0.or.p%prog%symbols(s)%is_saved.or. &
                       (p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=f))external_effect(f)=.true.
                end do
            end if
            if(p%prog%code(i)%op==op_environment_query)then
                environment_effect(f)=.true.
                do j=2,4
                    s=p%prog%code(i)%items(j)
                    if(s==0)cycle
                    s=p%prog%expressions(s)%symbol
                    if(p%prog%symbols(s)%scope<0.or.p%prog%symbols(s)%is_saved.or. &
                       (p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=f))external_effect(f)=.true.
                end do
            end if
            if(p%prog%code(i)%op==op_date_and_time)then
                date_time_effect(f)=.true.
                do j=1,4
                    s=p%prog%code(i)%items(j)
                    if(s==0)cycle
                    s=p%prog%expressions(s)%symbol
                    if(p%prog%symbols(s)%scope<0.or.p%prog%symbols(s)%is_saved.or. &
                       (p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=f))external_effect(f)=.true.
                end do
            end if
            s=module_write_target(p%prog%code(i))
            if(s>0) then
                if(valid_function_own_saved_write(p%prog,p%prog%code(i),f))then
                    own_save_effect(f)=.true.
                else if(valid_ordinary_subroutine_data(p%prog,p%prog%code(i)))then
                    ordinary_data_effect(f)=.true.
                else if(valid_function_module_assignment(p%prog,p%prog%code(i),f).or. &
                        scoped_path_release_effect(p%prog,i))then
                    module_assignment_effect(f)=.true.
                else if(valid_host_optional_matrix_store(p%prog,p%prog%code(i)))then
                    host_assignment_effect(f)=.true.;external_effect(f)=.true.
                else if(lexical_scratch_write(p%prog,p%prog%code(i)))then
                    lexical_scratch_effect(f)=.true.;host_assignment_effect(f)=.true.
                else if(contained_real_write(p%prog,p%prog%code(i)))then
                    host_assignment_effect(f)=.true.
                else if(valid_host_array_assignment(p%prog,p%prog%code(i),f))then
                    host_assignment_effect(f)=.true.
                else if(p%prog%symbols(s)%scope==0.and.p%prog%procedures(f)%main_host)then
                    if(p%prog%symbols(s)%rank>0)then
                        if(.not.valid_main_host_vector_result_assignment(p%prog,p%prog%code(i),check_effects=.true.).and. &
                           .not.valid_main_host_matrix_store(p%prog,p%prog%code(i)))then
                            call fail(p%diag,'Main-host vector assignment requires a detached side-effect-free function result', &
                                      p%prog%code(i)%line,p%prog%code(i)%column);return
                        end if
                    end if
                    external_effect(f)=.true.
                else
                    if((p%prog%symbols(s)%scope<0.or.p%prog%symbols(s)%is_saved.or. &
                       (p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=f)).and. &
                       .not.p%prog%symbols(s)%is_parameter) external_effect(f)=.true.
                end if
            end if
            if(p%prog%code(i)%op==op_invoke_callback)then
                if(.not.closed_quad_body(p%prog,f,.false.))external_effect(f)=.true.
            end if
            if(p%prog%code(i)%op==op_call) then
                if(valid_main_host_writable_call(p%prog,p%prog%code(i)).or. &
                   valid_main_host_out_column_call(p%prog,p%prog%code(i)))external_effect(f)=.true.
                do j=1,size(p%prog%code(i)%items)
                    s=p%prog%code(i)%items(j)
                    if(s==0) cycle
                    if(p%prog%symbols(p%prog%procedures(p%prog%code(i)%symbol)%args(j))%dummy_intent<2) cycle
                    if(valid_saved_data_out_slot(p%prog,p%prog%code(i),j))then
                        own_save_effect(f)=.true.
                        cycle
                    end if
                    if(valid_ordinary_column_call(p%prog,p%prog%code(i),j))then
                        ordinary_data_effect(f)=.true.
                        cycle
                    end if
                    s=p%prog%expressions(s)%symbol
                    if(s>0) then
                        if(p%prog%symbols(s)%scope<0.or.p%prog%symbols(s)%is_saved.or. &
                   (p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=f)) external_effect(f)=.true.
                    end if
                end do
            end if
            if(p%prog%code(i)%op==op_inquire_exist)then
                query_effect(f)=.true.
                if(p%prog%procedures(f)%is_subroutine)external_effect(f)=.true.
            end if
            select case(p%prog%code(i)%op)
            case(op_call)
                if(closed_scoped_ode_call(p%prog,p%prog%code(i),scoped_counters))then
                    if(scoped_counters)module_assignment_effect(f)=.true.
                    cycle
                end if
                edge_count=edge_count+1;targets(edge_count)=p%prog%code(i)%symbol
                next_edge(edge_count)=head(f);head(f)=edge_count
            case(op_print)
                if(p%prog%code(i)%a==0)then
                    stdout_effect(f)=.true.
                else
                    resource_effect(f)=.true.
                end if
            case(op_read_external)
                external_read_effect(f)=.true.
            case(op_read_stream)
                external_read_effect(f)=.true.;resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_close_keep)
                external_close_effect(f)=.true.
            case(op_close_delete)
                external_close_effect(f)=.true.;resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_open_read,op_open_write)
                external_open_effect(f)=.true.
                if(p%prog%code(i)%op==op_open_write)then
                    if(valid_virtual_readwrite_replace(p%prog,p%prog%code(i)))then
                        resource_effect(f)=.true.;external_effect(f)=.true.
                    end if
                end if
                if(allocated(p%prog%code(i)%items))then
                    if(size(p%prog%code(i)%items)==5)then
                        resource_effect(f)=.true.;external_effect(f)=.true.
                    end if
                end if
            case(op_open_action)
                external_open_effect(f)=.true.;resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_inquire_number_action)
                resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_inquire_file,op_inquire_opened,op_inquire_name,op_inquire_opened_name,op_write_external, &
                 op_inquire_file_opened_number_action,op_inquire_unit_action)
                resource_effect(f)=.true.
            case(op_write_stream)
                resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_rewind)
                resource_effect(f)=.true.;external_effect(f)=.true.
            case(op_write_defined)
                external_effect(f)=.true.
            end select
        end do
        do i=1,p%prog%ne
            associate(x=>p%prog%expressions(i))
            if(x%kind==ex_call.and.x%op=='command_argument_count'.and.x%scope>0) &
                argument_count_effect(x%scope)=.true.
            end associate
            if(p%prog%expressions(i)%kind/=ex_user_call) cycle
            associate(x=>p%prog%expressions(i))
            if(size(x%args)==1.and.size(p%prog%procedures(x%symbol)%args)==1)then
                s=p%prog%procedures(x%symbol)%args(1)
                if(valid_selected_record_owner_scalar_actual(p%prog,x%args(1),s,x%scope,require_body=.false.))then
                    if(.not.valid_selected_record_owner_scalar_actual(p%prog,x%args(1),s,x%scope))then
                        call fail(p%diag,'Selected owning record requires an inquiry-only ELEMENTAL function',x%line,x%column)
                        return
                    end if
                end if
            end if
            end associate
            if(module_actual_conflict(p%prog,p%prog%expressions(i)%symbol,p%prog%expressions(i)%args)) then
                call fail(p%diag,'Module actual also referenced through callee host/USE association is unsupported', &
                    p%prog%expressions(i)%line,p%prog%expressions(i)%column);return
            end if
            f=p%prog%expressions(i)%scope
            if(f<=0) cycle
            edge_count=edge_count+1;targets(edge_count)=p%prog%expressions(i)%symbol
            next_edge(edge_count)=head(f);head(f)=edge_count
        end do
        do f=1,n
            visited=.false.;visited(f)=.true.;top=1;pending(top)=f
            do while(top>0)
                node=pending(top);top=top-1;edge=head(node)
                do while(edge/=0)
                    j=targets(edge)
                    if(j==f.and..not.p%prog%procedures(f)%is_recursive) then
                        call error(p,'Recursive module function cycles require RECURSIVE on every participating procedure');return
                    end if
                    if(.not.visited(j)) then
                        visited(j)=.true.;top=top+1;pending(top)=j
                    end if
                    edge=next_edge(edge)
                end do
            end do
            if(p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_simple.or. &
               p%prog%procedures(f)%is_elemental.or.p%prog%procedures(f)%is_recursive)then
                if(any(visited.and.own_save_effect))then
                    call error(p,'Own SAVE writes are forbidden in PURE, SIMPLE, ELEMENTAL or RECURSIVE procedure chains');return
                end if
            end if
            if(.not.p%prog%procedures(f)%is_subroutine.and..not.p%prog%procedures(f)%has_impure_prefix) &
                ordinary_read_chain(f)=any(visited.and.external_read_effect)
            if(p%prog%procedures(f)%is_elemental)elemental_read_chain(f)=any(visited.and.external_read_effect)
            if(.not.p%prog%procedures(f)%is_subroutine.and..not.p%prog%procedures(f)%has_impure_prefix) &
                ordinary_close_chain(f)=any(visited.and.external_close_effect)
            if(p%prog%procedures(f)%is_elemental)elemental_close_chain(f)=any(visited.and.external_close_effect)
            if(.not.p%prog%procedures(f)%is_subroutine.and..not.p%prog%procedures(f)%has_impure_prefix) &
                ordinary_open_chain(f)=any(visited.and.external_open_effect)
            if(p%prog%procedures(f)%is_elemental)elemental_open_chain(f)=any(visited.and.external_open_effect)
            if(.not.p%prog%procedures(f)%is_subroutine.and..not.p%prog%procedures(f)%has_impure_prefix) &
                ordinary_resource_chain(f)=any(visited.and.resource_effect)
            if(p%prog%procedures(f)%is_elemental)elemental_resource_chain(f)=any(visited.and.resource_effect)
            if(p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_simple)then
                if(any(visited.and.external_read_effect))then
                    call error(p,'External READ is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.external_close_effect))then
                    call error(p,'CLOSE is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.external_open_effect))then
                    call error(p,'OPEN is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.resource_effect))then
                    call error(p,'Virtual resource INQUIRE/WRITE is forbidden in PURE or SIMPLE procedure chains');return
                end if
            end if
            if(p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_simple.or. &
               p%prog%procedures(f)%is_elemental)then
                if(any(visited.and.host_assignment_effect))then
                    call error(p,'Host array assignment is forbidden in PURE, SIMPLE or ELEMENTAL procedure chains');return
                end if
                if(any(visited.and.module_assignment_effect))then
                    call error(p,'Module assignment is forbidden in PURE, SIMPLE or ELEMENTAL procedure chains');return
                end if
            end if
            if(p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_simple)then
                if(any(visited.and.stdout_effect))then
                    call error(p,'Standard output is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.environment_effect))then
                    call error(p,'GET_ENVIRONMENT_VARIABLE is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.date_time_effect))then
                    call error(p,'DATE_AND_TIME is forbidden in PURE or SIMPLE procedure chains');return
                end if
                if(any(visited.and.random_init_effect))then
                    call error(p,'Random state controls are forbidden in PURE or SIMPLE procedure chains');return
                end if
            end if
            if(p%prog%procedures(f)%is_pure.or.p%prog%procedures(f)%is_simple.or. &
               p%prog%procedures(f)%is_elemental)then
                if(any(visited.and.argument_count_effect))then
                    call error(p,'COMMAND_ARGUMENT_COUNT is unsupported in PURE, SIMPLE or ELEMENTAL procedure chains');return
                end if
                if(any(visited.and.query_effect))then
                    call error(p,'Catalog queries are forbidden in PURE, SIMPLE or ELEMENTAL procedure chains');return
                end if
            end if
            if(p%prog%procedures(f)%is_subroutine.or.p%prog%procedures(f)%has_impure_prefix) cycle
            ! A contained writer may mutate its host dummy only when that host
            ! is entered below this ordinary function, not a captured older frame.
            ! The runtime independently checks concrete activation identities.
            do j=1,n
                if(.not.visited(j).or..not.host_assignment_effect(j))cycle
                if(j==f.and.(contained_real_writer(p%prog,f).or.lexical_scratch_effect(j)))cycle
                host=p%prog%procedures(j)%parent_procedure
                if(host<1.or.host>n)then
                    call error(p,'Invalid host array assignment owner');return
                end if
                if(lexical_scratch_effect(j).and.host==f)cycle
                if(.not.visited(host))then
                    call error(p,'Host array assignment escapes ordinary function activation');return
                end if
                ancestor=f
                do depth=1,n
                    if(ancestor==host)then
                        call error(p,'Host array assignment escapes ordinary function activation');return
                    end if
                    if(ancestor==0)exit
                    if(ancestor<1.or.ancestor>n)then
                        call error(p,'Invalid procedure ancestry for host array assignment');return
                    end if
                    ancestor=p%prog%procedures(ancestor)%parent_procedure
                end do
                if(ancestor/=0)then
                    call error(p,'Cyclic procedure ancestry for host array assignment');return
                end if
            end do
            if(any(visited.and.ordinary_data_effect))then
                    if(.not.stateful_scalar_entry(p%prog,f))then
                        call error(p,'External module data updates require a validated ordinary scalar function');return
                    end if
                end if
                if(any(visited.and.external_effect)) then
                call error(p,'External side effects inside ordinary functions are unsupported');return
            end if
        end do
        ! Legacy explicit IMPURE ELEMENTAL readers remain admitted, but an
        ! ELEMENTAL ancestor cannot use the new ordinary-function READ path.
        do f=1,n
            if(.not.p%prog%procedures(f)%is_elemental.and. &
               (p%prog%procedures(f)%is_subroutine.or.p%prog%procedures(f)%has_impure_prefix))cycle
            visited=.false.;visited(f)=.true.;top=1;pending(top)=f
            do while(top>0)
                node=pending(top);top=top-1;edge=head(node)
                do while(edge/=0)
                    j=targets(edge)
                    if(.not.visited(j))then
                        visited(j)=.true.;top=top+1;pending(top)=j
                    end if
                    edge=next_edge(edge)
                end do
            end do
            if(p%prog%procedures(f)%is_elemental)then
                if(any(visited.and.ordinary_read_chain))then
                    call error(p,'Ordinary-function READ is forbidden under ELEMENTAL procedures');return
                end if
                if(any(visited.and.ordinary_close_chain))then
                    call error(p,'Ordinary-function CLOSE is forbidden under ELEMENTAL procedures');return
                end if
                if(any(visited.and.ordinary_open_chain))then
                    call error(p,'Ordinary-function OPEN is forbidden under ELEMENTAL procedures');return
                end if
                if(any(visited.and.ordinary_resource_chain))then
                    call error(p,'Ordinary-function resource INQUIRE/WRITE is forbidden under ELEMENTAL procedures');return
                end if
            end if
            if(.not.p%prog%procedures(f)%is_subroutine.and..not.p%prog%procedures(f)%has_impure_prefix)then
                if(any(visited.and.elemental_read_chain))then
                    call error(p,'ELEMENTAL READ is forbidden under ordinary functions');return
                end if
                if(any(visited.and.elemental_close_chain))then
                    call error(p,'ELEMENTAL CLOSE is forbidden under ordinary functions');return
                end if
                if(any(visited.and.elemental_open_chain))then
                    call error(p,'ELEMENTAL OPEN is forbidden under ordinary functions');return
                end if
                if(any(visited.and.elemental_resource_chain))then
                    call error(p,'ELEMENTAL resource INQUIRE/WRITE is forbidden under ordinary functions');return
                end if
            end if
        end do
    end subroutine

    subroutine lex(source,p,byte_limit)
        character(*), intent(in) :: source
        type(parser_t), intent(inout) :: p
        integer,intent(in),optional::byte_limit
        integer :: i,j,n,line,col,start,linecol,k,ios,cap
        character :: c
        character(32) :: limit_text
        character(:),allocatable :: text
        logical :: real_token
        cap=max_source_bytes
        if(present(byte_limit))cap=byte_limit
        if(len(source,kind=int64)>int(cap,int64)) then
            write(limit_text,'(i0)') cap
            call fail(p%diag,'Source exceeds the '//trim(limit_text)//'-byte prototype limit')
            return
        end if
        n=len(source)
        ! Grow with the actual token count instead of reserving the new ceiling
        ! on every small source. Reject oversize source before any token storage.
        allocate(p%tokens(min(256,p%token_limit)),stat=ios)
        if(ios/=0) then
            call fail(p%diag,'Cannot allocate token buffer')
            return
        end if
        i=1; line=1; col=1
        do while(i<=n)
            c=source(i:i)
            if(iachar(c)>126 .or. (iachar(c)<32 .and. c/=achar(10) .and. c/=achar(13) .and. c/=achar(9))) then
                call fail(p%diag,'Only ASCII free-form source is supported',line,col)
                return
            end if
            if(col>132 .and. c/=achar(10) .and. c/=achar(13)) then
                call fail(p%diag,'Source lines longer than 132 columns are unsupported',line,col)
                return
            end if
            if(c==' ' .or. c==achar(9) .or. c==achar(13)) then
                i=i+1; col=col+1; cycle
            end if
            if(c=='&') then
                i=i+1; col=col+1
                do while(i<=n)
                    if(source(i:i)/=' '.and.source(i:i)/=achar(9).and.source(i:i)/=achar(13)) exit
                    i=i+1; col=col+1
                end do
                if(i<=n) then
                    if(source(i:i)=='!') then
                        do while(i<=n)
                            if(source(i:i)==achar(10)) exit
                            i=i+1; col=col+1
                        end do
                    end if
                end if
                if(i>n) then
                    call fail(p%diag,'Continuation requires a following source line',line,col); return
                end if
                if(source(i:i)/=achar(10)) then
                    call fail(p%diag,'Trailing continuation marker must end its source line',line,col); return
                end if
                i=i+1; line=line+1; col=1
                do while(i<=n)
                    do while(i<=n)
                        if(source(i:i)/=' '.and.source(i:i)/=achar(9).and.source(i:i)/=achar(13)) exit
                        i=i+1; col=col+1
                    end do
                    if(i>n) exit
                    if(source(i:i)=='!') then
                        do while(i<=n)
                            if(source(i:i)==achar(10)) exit
                            i=i+1; col=col+1
                        end do
                    end if
                    if(i>n) exit
                    if(source(i:i)/=achar(10)) exit
                    i=i+1; line=line+1; col=1
                end do
                if(i>n) then
                    call fail(p%diag,'Continuation requires a following statement fragment',line,col); return
                end if
                if(source(i:i)=='&') then
                    i=i+1; col=col+1
                end if
                cycle
            end if
            if(c=='!') then
                do while(i<=n)
                    if(source(i:i)==achar(10)) exit
                    i=i+1; col=col+1
                end do
                cycle
            end if
            if(c==achar(10) .or. c==';') then
                call token(p,tk_eol,';',line,col)
                i=i+1
                if(c==achar(10)) then
                    line=line+1; col=1
                else
                    col=col+1
                end if
                cycle
            end if
            start=i; linecol=col
            if(letter(c)) then
                i=i+1
                do while(i<=n)
                    c=source(i:i)
                    if(.not.letter(c) .and. .not.digit(c) .and. c/='_') exit
                    i=i+1
                end do
                if(i-start>63) then
                    call fail(p%diag,'Name exceeds 63 characters',line,linecol)
                    return
                end if
                call token(p,tk_name,lower(source(start:i-1)),line,linecol)
            else if(c=='"' .or. c=="'") then
                call scan_free_character_literal(source,p,i,line,col)
                if(p%diag%code/=0)return
                cycle ! The scanner leaves the exact physical coordinates.
            else if(digit(c) .or. decimal_start(source,i)) then
                real_token=.false.
                do while(i<=n)
                    if(.not.digit(source(i:i))) exit
                    i=i+1
                end do
                if(i<=n) then
                    if(source(i:i)=='.'.and..not.dotted_start(source,i)) then
                        real_token=.true.; i=i+1
                        do while(i<=n)
                            if(.not.digit(source(i:i))) exit
                            i=i+1
                        end do
                    end if
                end if
                if(i<=n) then
                    c=lower(source(i:i))
                    if(c=='e'.or.c=='d') then
                        real_token=.true.; i=i+1
                        if(i<=n) then
                            if(source(i:i)=='+' .or. source(i:i)=='-') i=i+1
                        end if
                        j=i
                        do while(i<=n)
                            if(.not.digit(source(i:i))) exit
                            i=i+1
                        end do
                        if(i==j) then
                            call fail(p%diag,'Exponent has no digits',line,linecol)
                            return
                        end if
                    end if
                end if
                if(i<=n) then
                    if(source(i:i)=='_') then
                        i=i+1; j=i
                        do while(i<=n)
                            if(.not.letter(source(i:i)).and..not.digit(source(i:i)).and.source(i:i)/='_') exit
                            i=i+1
                        end do
                        if(i==j) then
                            call fail(p%diag,'Missing literal kind suffix',line,linecol); return
                        end if
                    end if
                end if
                k=tk_integer
                if(real_token) k=tk_real
                call token(p,k,source(start:i-1),line,linecol)
            else if(c=='.') then
                i=i+1
                do while(i<=n)
                    if(.not.letter(source(i:i))) exit
                    i=i+1
                end do
                if(i>n) then
                    call fail(p%diag,'Incomplete dotted operator',line,linecol)
                    return
                end if
                if(source(i:i)/='.') then
                    call fail(p%diag,'Unknown dotted token',line,linecol)
                    return
                end if
                i=i+1
                text=lower(source(start:i-1))
                select case(text)
                case('.true.','.false.','.and.','.or.','.not.','.eqv.','.neqv.','.eq.','.ne.','.lt.','.le.','.gt.','.ge.')
                    call token(p,tk_op,text,line,linecol)
                case default
                    if(.not.custom_operator(text)) then
                        call fail(p%diag,'Defined operator names require 1 to 14 letters',line,linecol)
                        return
                    end if
                    call token(p,tk_op,text,line,linecol)
                end select
            else
                text=c; i=i+1
                if(i<=n) then
                    select case(text//source(i:i))
                    case('::','**','<=','>=','==','/=','=>','//')
                        text=text//source(i:i); i=i+1
                    end select
                end if
                select case(text)
                case('::','**','<=','>=','==','/=','=>','//','%','+','-','*','/','<','>','=',',','(',')',':','[',']')
                    call token(p,tk_op,text,line,linecol)
                case default
                    call fail(p%diag,'Unsupported source token: '//text,line,linecol)
                    return
                end select
            end if
            col=col+i-start
            if(col>133) then
                call fail(p%diag,'Source lines longer than 132 columns are unsupported',line,133)
                return
            end if
            if(p%diag%code/=0) return
        end do
        call token(p,tk_eol,';',line,col)
        call token(p,tk_eof,'<eof>',line,col)
    end subroutine

    ! Character context is stricter than statement continuation: both
    ! markers are required, and ! in a resumed fragment is literal data.
    ! Build logical raw spelling and decoded value in bounded grow buffers;
    ! neither retains discarded whitespace, comments, or line separators.
    subroutine scan_free_character_literal(source,p,i,line,col)
        character(*),intent(in)::source
        type(parser_t),intent(inout)::p
        integer,intent(inout)::i,line,col
        integer,parameter::literal_limit=65536,raw_limit=2*literal_limit+2
        character(:),allocatable::raw,value,grown
        character::quote,c
        integer::n,rused,vused,j,opening_line,opening_col,ios,capacity
        logical::continued,doubled
        opening_line=line;opening_col=col
        n=len(source);quote=source(i:i);continued=.false.
        allocate(character(128)::raw,value,stat=ios)
        if(ios/=0)goto 910
        raw(1:1)=quote;rused=1;vused=0
        i=i+1;col=col+1
        do while(i<=n)
            c=source(i:i)
            if(is_line_end(c))exit
            if(.not.check_cell(c,line,col))return
            if(c=='&')then
                j=i+1
                do while(j<=n)
                    if(.not.is_blank(source(j:j)))exit
                    j=j+1
                end do
                if(j<=n)then
                    if(is_line_end(source(j:j)))then
                        if(col+j-i-1>132)then
                            call fail(p%diag,'Source lines longer than 132 columns are unsupported',line,133)
                            return
                        end if
                        continued=.true.
                        i=j
                        call next_line()
                        if(.not.resume_literal())return
                        cycle
                    end if
                end if
            end if
            doubled=.false.
            if(c==quote.and.i<n) doubled=source(i+1:i+1)==quote
            if(.not.push(raw,rused,raw_limit,c,merge(2,1,doubled)))return
            if(c==quote.and..not.doubled)then
                i=i+1;col=col+1
                call token(p,tk_string,value(:vused),opening_line,opening_col)
                if(p%diag%code/=0)return
                p%tokens(p%n)%raw=raw(:rused)
                p%tokens(p%n)%character_continued=continued
                return
            end if
            if(doubled.and.col>=132)then
                call fail(p%diag,'Source lines longer than 132 columns are unsupported',line,133)
                return
            end if
            if(.not.push(value,vused,literal_limit,c,1))return
            i=i+merge(2,1,doubled);col=col+merge(2,1,doubled)
        end do
        call fail(p%diag,'Unterminated character literal',opening_line,opening_col)
        return
910     call fail(p%diag,'Cannot allocate character literal buffer',opening_line,opening_col)
    contains
        pure logical function is_blank(ch)
            character,intent(in)::ch
            is_blank=ch==' '.or.ch==achar(9)
        end function
        pure logical function is_line_end(ch)
            character,intent(in)::ch
            is_line_end=ch==achar(10).or.ch==achar(13)
        end function
        logical function check_cell(ch,l,k) result(ok)
            character,intent(in)::ch
            integer,intent(in)::l,k
            ok=.false.
            if(k>132)then
                call fail(p%diag,'Source lines longer than 132 columns are unsupported',l,133)
            else if(iachar(ch)>126.or.(iachar(ch)<32.and.ch/=achar(9)))then
                call fail(p%diag,'Only ASCII free-form source is supported',l,k)
            else
                ok=.true.
            end if
        end function
        subroutine next_line()
            if(source(i:i)==achar(13).and.i<n)then
                if(source(i+1:i+1)==achar(10))i=i+1
            end if
            i=i+1;line=line+1;col=1
        end subroutine
        logical function resume_literal() result(ok)
            ok=.false.
            do while(i<=n)
                do while(i<=n)
                    if(.not.is_blank(source(i:i)))exit
                    if(.not.check_cell(source(i:i),line,col))return
                    i=i+1;col=col+1
                end do
                if(i>n)exit
                if(source(i:i)=='!')then
                    ! Reuse the same treatment of ordinary comment spans:
                    ! no comment payload is parsed as a literal fragment.
                    do while(i<=n)
                        if(is_line_end(source(i:i)))exit
                        i=i+1;col=col+1
                    end do
                    if(i>n)exit
                end if
                if(is_line_end(source(i:i)))then
                    call next_line()
                    cycle
                end if
                if(.not.check_cell(source(i:i),line,col))return
                if(source(i:i)/='&')then
                    call fail(p%diag,'Continued character literal requires a leading &',line,col)
                    return
                end if
                i=i+1;col=col+1
                ok=.true.
                return
            end do
            call fail(p%diag,'Continued character literal requires a following source fragment',opening_line,opening_col)
        end function
        logical function push(buffer,used,limit,ch,copies) result(ok)
            character(:),allocatable,intent(inout)::buffer
            integer,intent(inout)::used
            integer,intent(in)::limit,copies
            character,intent(in)::ch
            ok=.false.
            if(copies>limit-used)then
                call fail(p%diag,'Character literal exceeds the 65536-byte prototype limit',opening_line,opening_col)
                return
            end if
            if(used+copies>len(buffer))then
                capacity=min(limit,max(used+copies,2*len(buffer)))
                allocate(character(capacity)::grown,stat=ios)
                if(ios/=0)then
                    call fail(p%diag,'Cannot grow character literal buffer',opening_line,opening_col)
                    return
                end if
                grown(:used)=buffer(:used)
                call move_alloc(grown,buffer)
            end if
            buffer(used+1:used+copies)=repeat(ch,copies)
            used=used+copies
            ok=.true.
        end function
    end subroutine

    subroutine token(p,kind,text,line,col)
        type(parser_t),intent(inout)::p
        integer,intent(in)::kind,line,col
        character(*),intent(in)::text
        type(token_t),allocatable::grown(:)
        integer::capacity,ios,i
        character(32)::limit_text
        if(p%diag%code/=0) return
        if(p%n>=p%token_limit) then
            write(limit_text,'(i0)') p%token_limit
            call fail(p%diag,'Token limit exceeded ('//trim(limit_text)//' including final separator and EOF)',line,col)
            return
        end if
        if(p%n==size(p%tokens)) then
            capacity=size(p%tokens)+min(size(p%tokens),p%token_limit-size(p%tokens))
            allocate(grown(capacity),stat=ios)
            if(ios/=0) then
                call fail(p%diag,'Cannot grow token buffer',line,col)
                return
            end if
            do i=1,p%n
                call move_alloc(p%tokens(i)%text,grown(i)%text)
                call move_alloc(p%tokens(i)%raw,grown(i)%raw)
                grown(i)%kind=p%tokens(i)%kind
                grown(i)%line=p%tokens(i)%line
                grown(i)%column=p%tokens(i)%column
                grown(i)%character_continued=p%tokens(i)%character_continued
            end do
            call move_alloc(grown,p%tokens)
        end if
        p%n=p%n+1
        p%tokens(p%n)=token_t(text=text,kind=kind,line=line,column=col)
    end subroutine
    pure logical function letter(c)
        character,intent(in)::c
        letter=(c>='a'.and.c<='z').or.(c>='A'.and.c<='Z')
    end function
    pure logical function digit(c)
        character,intent(in)::c
        digit=c>='0'.and.c<='9'
    end function
    pure logical function decimal_start(s,i)
        character(*),intent(in)::s
        integer,intent(in)::i
        decimal_start=.false.
        if(s(i:i)/='.') return
        if(i>=len(s)) return
        decimal_start=digit(s(i+1:i+1))
    end function
    pure logical function dotted_start(s,i)
        character(*),intent(in)::s
        integer,intent(in)::i
        integer::j
        dotted_start=.false.
        if(s(i:i)/='.') return
        j=i+1
        do while(j<=len(s))
            if(.not.letter(s(j:j))) exit
            j=j+1
        end do
        if(j>len(s).or.j==i+1) return
        dotted_start=s(j:j)=='.'
    end function
    function peek(p) result(s)
        type(parser_t),intent(in)::p
        character(:),allocatable::s
        s=p%tokens(p%p)%text
    end function
    subroutine error(p,message)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::message
        call fail(p%diag,message,p%tokens(p%p)%line,p%tokens(p%p)%column)
    end subroutine
    subroutine expect(p,text)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::text
        if(p%diag%code/=0) return
        if(p%tokens(p%p)%kind==tk_string.or.peek(p)/=text) then
            call error(p,'Expected '//text//', found '//peek(p))
            return
        end if
        p%p=p%p+1
    end subroutine
    logical function take(p,text)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::text
        take=.false.
        if(p%diag%code/=0) return
        ! Quoted spellings are data, never grammar punctuation or keywords.
        if(p%tokens(p%p)%kind==tk_string) return
        if(peek(p)/=text) return
        take=.true.; p%p=p%p+1
    end function
    subroutine skip_lines(p)
        type(parser_t),intent(inout)::p
        if(p%diag%code/=0) return
        do while(p%tokens(p%p)%kind==tk_eol)
            p%p=p%p+1
        end do
    end subroutine
    subroutine finish_line(p)
        type(parser_t),intent(inout)::p
        if(p%diag%code/=0) return
        if(p%tokens(p%p)%kind/=tk_eol) then
            call error(p,'Unexpected trailing token: '//peek(p))
            return
        end if
        call skip_lines(p)
    end subroutine
    integer function declaration_type(p) result(t)
        type(parser_t),intent(in)::p
        t=declaration_type_at(p,p%p)
    end function
    integer function declaration_type_at(p,at) result(t)
        type(parser_t),intent(in)::p
        integer,intent(in)::at
        t=type_name(p%tokens(at)%text)
        ! DOUBLE and DOUBLEPRECISION remain legal identifiers. In a local
        ! specification/execution boundary, assignment syntax ends declarations.
        if(p%tokens(at)%text=='double'.and.p%tokens(at+1)%text/='precision') t=0
        if(p%tokens(at)%text=='doubleprecision') then
            select case(p%tokens(at+1)%text)
            case('=','=>','(');t=0
            end select
        end if
    end function
    integer function type_name(s) result(t)
        character(*),intent(in)::s
        t=0
        select case(s)
        case('integer'); t=ty_integer
        case('real','double','doubleprecision'); t=ty_real
        case('complex'); t=ty_complex
        case('logical'); t=ty_logical
        case('character'); t=ty_character
        case('type','class'); t=ty_derived_base
        end select
    end function
    logical function contextual_error_declarator(p,name,dtype,rkind,has_attributes) result(ok)
        type(parser_t),intent(in)::p
        character(*),intent(in)::name
        integer,intent(in)::dtype,rkind
        logical,intent(in)::has_attributes
        ok=.false.
        ! Only an explicit plain local REAL scalar in a declaration can
        ! introduce this spelling. Keep general name slots unchanged.
        if(name/='error'.or.dtype/=ty_real.or.(rkind/=4.and.rkind/=8).or. &
           p%scope<0.or.p%lexical_block/=0.or.has_attributes.or.p%p>=p%n)return
        associate(next=>p%tokens(p%p+1))
        ok=next%kind==tk_eol.or.next%kind==tk_eof.or.(next%kind==tk_op.and.next%text==',')
        end associate
    end function
    logical function local_scalar_size_declarator(p,name,dtype,rkind,has_attributes) result(ok)
        type(parser_t),intent(in)::p
        character(*),intent(in)::name
        integer,intent(in)::dtype,rkind
        logical,intent(in)::has_attributes
        ok=.false.
        ! SIZE is an intrinsic only when name lookup finds no data binding.
        ! Admit plain local scalars without changing the general name slots
        ! or admitting array, dummy, PARAMETER or explicit intrinsic declarations.
        if(name/='size'.or.(dtype/=ty_integer.and.dtype/=ty_real).or.(rkind/=4.and.rkind/=8).or. &
           p%scope<0.or.has_attributes.or.p%p>=p%n)return
        associate(next=>p%tokens(p%p+1))
        ok=next%kind==tk_eol.or.next%kind==tk_eof.or.(next%kind==tk_op.and.next%text==',')
        end associate
    end function
    logical function local_vector_size_declarator(p,name,dtype,rkind,dim_start,other_attributes) result(ok)
        type(parser_t),intent(in)::p
        character(*),intent(in)::name
        integer,intent(in)::dtype,rkind,dim_start
        logical,intent(in)::other_attributes
        ok=.false.
        if(name/='size'.or.(dtype/=ty_integer.and.dtype/=ty_real).or.(rkind/=4.and.rkind/=8).or. &
           p%scope/=0.or.p%lexical_block/=0.or.other_attributes.or.p%p>=p%n)return
        associate(next=>p%tokens(p%p+1))
        ok=(next%kind==tk_op.and.next%text=='(').or. &
           (dim_start/=0.and.(next%kind==tk_eol.or.next%kind==tk_eof.or.(next%kind==tk_op.and.next%text==',')))
        end associate
    end function
    logical function reserved(s)
        character(*),intent(in)::s
        ! PROCEDURE is a name in data/dummy/keyword positions. Its actual
        ! MODULE PROCEDURE and type-binding clauses are recognized by their
        ! enclosing grammar, not by reserving the spelling in every name slot.
        ! CHAR is resolved as a declared name before intrinsic dispatch; the
        ! spelling alone must not reject ordinary data or procedure names.
        ! IN/OUT/INOUT are contextual selectors within INTENT(...).
        reserved=.true.
        select case(s)
        case('program','end','implicit','none','integer','real','logical','print','if','then','else','elseif', &
             'endif','enddo','do','exit','cycle','forall','endforall','where','elsewhere','endwhere', &
             'pointer','null','nullify','associated','allocatable','allocate','deallocate','allocated','optional','present','abs','mod','modulo','selected_int_kind','selected_real_kind','int','nint','floor','ceiling','parameter','module','contains','function','use','intent', &
             'subroutine','call','return','error','stop','pure','simple','recursive','elemental','impure','private','public','only','character', &
             'exp','log','log10','sqrt','erfc','sinh','cosh','tanh','sin','cos','tan','size','lbound','ubound','random_number','select','trim','achar','len', &
             'type','class','interface','operator','write')
        case default
            reserved=.false.
        end select
    end function
    integer function find_symbol(p,name,include_inactive_implicit_do) result(index)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::name
        logical,optional,intent(in)::include_inactive_implicit_do
        integer::i,host,m,b
        logical::visible,implicit_lookup
        implicit_lookup=.false.
        if(present(include_inactive_implicit_do))implicit_lookup=include_inactive_implicit_do
        index=0; host=p%scope
        b=p%lexical_block
        do while(b>0)
            do i=1,p%prog%ns
                if(p%prog%symbols(i)%name==name.and.p%prog%symbols(i)%scope==p%scope.and. &
                   p%prog%symbols(i)%lexical_block==b)then
                    index=i;return
                end if
            end do
            b=p%prog%blocks(b)%parent
        end do
        do i=1,p%prog%ns
            if(p%pending_constructor_declaration(i)/=0)cycle
            if(p%prog%symbols(i)%name==name.and.p%prog%symbols(i)%scope==p%scope.and. &
               p%prog%symbols(i)%lexical_block==0) then
                if(p%prog%symbols(i)%is_implicit_main_do)then
                    if(p%scope/=0.or.p%lexical_block/=0)cycle
                    if(.not.implicit_lookup.and..not.any(p%active_do==i))cycle
                end if
                index=i; return
            end if
        end do
        index=procedure_use_symbol(p%prog,p%scope,name)
        if(index<0)then
            index=0;call error(p,'Ambiguous procedure-local USE-associated data: '//name);return
        end if
        if(index>0)return
        if(in_standalone_external(p))return ! no MAIN parameters or USE association
        if(p%scope>0) then
            host=p%prog%procedures(p%scope)%parent_procedure
            if(host>0.or.p%prog%procedures(p%scope)%main_host) then
                do i=1,p%prog%ns
                    if(p%prog%symbols(i)%scope==host.and.p%prog%symbols(i)%name==name.and. &
                       p%prog%symbols(i)%lexical_block==0) then
                        if(host==0.and..not.host_symbol_visible(p%prog,i,p%scope).and. &
                           .not.valid_main_host_char_array(p%prog,i,p%scope))return
                        if(p%prog%symbols(i)%is_implicit_procedure_scalar)return
                        index=i;return
                    end if
                end do
            end if
            if(host>0)then
                if(standalone_external_procedure(p%prog%procedures(host)))then
                    index=procedure_use_symbol(p%prog,host,name)
                    if(index<0)then
                        index=0
                        call error(p,'Ambiguous host-associated data: '//name)
                    end if
                    return
                end if
            end if
            host=-p%prog%procedures(p%scope)%module_id
        end if
        index=renamed_use_symbol(p,name)
        if(index<0)then
            index=0;call error(p,'Ambiguous USE-associated constant: '//name);return
        end if
        do i=1,p%prog%ns
            if(i==index)cycle
            if(p%prog%symbols(i)%lexical_block/=0)cycle
            if(p%prog%symbols(i)%name/=name) cycle
            if(p%prog%symbols(i)%scope>=0.and..not.p%prog%symbols(i)%is_parameter.and. &
               .not.valid_ieee_finite_import(p%prog%symbols(i))) cycle
            visible=.false.; m=-p%prog%symbols(i)%scope
            if(host<0) then
                visible=p%prog%symbols(i)%scope==host
                if(m>0.and..not.visible) visible=p%prog%symbols(i)%is_public.and.imported(p,m,name)
            else if(host==0) then
                visible=p%prog%symbols(i)%scope==0
                if(m>0) visible=p%prog%symbols(i)%is_public.and.imported(p,m,name)
            end if
            if(.not.visible) cycle
            if(index/=0) then
                if(p%prog%symbols(index)%is_parameter.and.p%prog%symbols(i)%is_parameter) then
                    call error(p,'Ambiguous USE-associated constant: '//name)
                else
                    call error(p,'Ambiguous USE-associated data: '//name)
                end if
                return
            end if
            index=i
        end do
    end function
    ! Append sites pass local instruction/expression values, not aliases
    ! into the table. Keep every existing index and transfer owned payloads
    ! without a second, unchecked allocation during table growth.
    subroutine grow_expressions(p)
        type(parser_t),intent(inout)::p
        type(expr_t),allocatable::grown(:)
        integer,allocatable::args(:)
        character(:),allocatable::value_text
        type(record_value_t),allocatable::value_record
        integer::new_size,ios,j
        new_size=min(max_expressions,2*size(p%prog%expressions))
        allocate(grown(new_size),stat=ios)
        if(ios/=0)then
            call error(p,'Unable to grow expression storage');return
        end if
        do j=1,p%prog%ne
            associate(old=>p%prog%expressions(j))
            call move_alloc(old%args,args)
            call move_alloc(old%value%s,value_text)
            call move_alloc(old%value%record,value_record)
            grown(j)=old
            end associate
            call move_alloc(args,grown(j)%args)
            call move_alloc(value_text,grown(j)%value%s)
            call move_alloc(value_record,grown(j)%value%record)
        end do
        call move_alloc(grown,p%prog%expressions)
    end subroutine
    subroutine grow_instructions(p)
        type(parser_t),intent(inout)::p
        type(instruction_t),allocatable::grown(:)
        integer,allocatable::items(:)
        character(:),allocatable::format
        integer::new_size,ios,j
        new_size=min(max_instructions,2*size(p%prog%code))
        allocate(grown(new_size),stat=ios)
        if(ios/=0)then
            call error(p,'Unable to grow instruction storage');return
        end if
        do j=1,p%prog%nc
            associate(old=>p%prog%code(j))
            call move_alloc(old%items,items)
            call move_alloc(old%format,format)
            grown(j)=old
            end associate
            call move_alloc(items,grown(j)%items)
            call move_alloc(format,grown(j)%format)
        end do
        call move_alloc(grown,p%prog%code)
    end subroutine
    subroutine grow_named_do(p)
        type(parser_t),intent(inout)::p
        integer,allocatable::scopes(:),blocks(:)
        character(63),allocatable::names(:)
        integer::new_size,ios,n
        n=p%named_do_count
        new_size=min(max_instructions,2*size(p%named_do_scope))
        allocate(scopes(new_size),blocks(new_size),names(new_size),stat=ios)
        if(ios/=0)then
            call error(p,'Unable to grow named DO storage');return
        end if
        scopes(:n)=p%named_do_scope(:n);blocks(:n)=p%named_do_lexical(:n);names(:n)=p%named_do_names(:n)
        call move_alloc(scopes,p%named_do_scope)
        call move_alloc(blocks,p%named_do_lexical)
        call move_alloc(names,p%named_do_names)
    end subroutine
    integer function add_expr(p,e,main_matrix_actual,main_matrix_store_lhs) result(index)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(in)::e
        logical,intent(in),optional::main_matrix_actual,main_matrix_store_lhs
        logical::caller_matrix,store_lhs
        index=0;caller_matrix=.false.;store_lhs=.false.
        if(present(main_matrix_actual))then
            if(main_matrix_actual.and.e%kind==ex_variable) &
                caller_matrix=valid_main_host_matrix_symbol(p%prog,e%symbol,p%scope,p%lexical_block).or. &
                    valid_main_host_flat_record_symbol(p%prog,e%symbol,p%scope,p%lexical_block)
            if(main_matrix_actual.and.e%kind==ex_section) &
                caller_matrix=valid_main_host_matrix_symbol(p%prog,e%symbol,p%scope,p%lexical_block,section=.true.)

        end if
        if(present(main_matrix_store_lhs))then
            if(main_matrix_store_lhs.and.e%kind==ex_section) &
                store_lhs=valid_main_host_matrix_store_symbol(p%prog,e%symbol,p%scope,p%lexical_block)
        end if
        if(p%diag%code/=0) return
        if(p%prog%ne>=max_expressions) then
            call error(p,'Expression limit exceeded'); return
        end if
        if(e%kind==ex_variable.or.e%kind==ex_element.or.e%kind==ex_section.or.e%kind==ex_substring.or.e%kind==ex_gather_rows) then
            if(e%symbol>0)then
                if(p%prog%symbols(e%symbol)%assumed_size.and.e%kind/=ex_element.and. &
                   .not.(p%record_gather_call_parse.and.e%kind==ex_variable.and. &
                         (heap_assumed_owner(p%prog,e%symbol,p%scope).or. &
                          index_edit_owner(p%prog,e%symbol,p%scope).or. &
                          indexed_heap_star_slot(p%prog,e%symbol,p%scope)>0)))then
                    if(e%kind==ex_section.and.e%right==0)then
                        call error(p,'Assumed-size section requires an explicit upper bound');return
                    end if
                    if(p%prog%symbols(e%symbol)%rank/=1.or. &
                       (e%kind/=ex_section.and.e%kind/=ex_gather_rows))then
                        call error(p,'Assumed-size arrays require scalar indices or bounded rank-one sections')
                        return
                    end if
                end if
            end if
            if(e%symbol>0.and.p%scope>0) then
                if((p%prog%symbols(e%symbol)%scope>0.and.p%prog%symbols(e%symbol)%scope/=p%scope).or. &
                   (p%prog%symbols(e%symbol)%scope==0.and.p%prog%procedures(p%scope)%main_host)) then
                    if(.not.host_symbol_visible(p%prog,e%symbol,p%scope).and..not.caller_matrix.and..not.store_lhs.and. &
                       .not.(e%kind==ex_variable.and.contained_main_row_value_symbol(p%prog,e%symbol,p%scope,p%lexical_block)).and. &
                       .not.(e%kind==ex_element.and.valid_main_host_char_array(p%prog,e%symbol,p%scope))) then
                        call error(p,'Unsupported internal procedure host capture');return
                    end if
                end if
                if(p%prog%symbols(e%symbol)%scope<0.and..not.p%prog%symbols(e%symbol)%is_parameter.and. &
                   p%prog%procedures(p%scope)%is_simple) then
                    call error(p,'SIMPLE procedure cannot reference mutable module data');return
                end if
            end if
        end if
        if(p%prog%ne==size(p%prog%expressions))then
            call grow_expressions(p)
            if(p%diag%code/=0)return
        end if
        p%prog%ne=p%prog%ne+1
        index=p%prog%ne; p%prog%expressions(index)=e
        p%prog%expressions(index)%scope=p%scope
        p%prog%expressions(index)%lexical_block=p%lexical_block
        if(e%kind==ex_variable.and.valid_main_host_elemental_real_reader(p%prog,e%symbol,p%scope))then
            if(.not.valid_main_host_elemental_real_reference(p%prog,p%prog%expressions(index)))then
                call error(p,'Invalid MAIN-host scalar REAL reference in ELEMENTAL function');return
            end if
        end if
        if(e%typ==ty_character) then
            select case(e%kind)
            case(ex_literal)
                if(allocated(e%value%s)) p%prog%expressions(index)%character_len=len(e%value%s)
            case(ex_variable,ex_element,ex_section)
                p%prog%expressions(index)%character_len=p%prog%symbols(e%symbol)%character_len
            case(ex_user_call)
                p%prog%expressions(index)%character_len=p%prog%symbols( &
                    p%prog%procedures(e%symbol)%result_symbol)%character_len
            end select
        end if
        if(valid_main_host_char_array(p%prog,e%symbol,p%scope).and.e%kind==ex_element)then
            if(.not.valid_main_host_char_element(p%prog,index))then
                call error(p,'MAIN-host allocatable CHARACTER requires a checked scalar element read');return
            end if
        end if
    end function
    subroutine check_module_write(p,s,allow_function_assignment,allow_main_assignment,allow_own_saved_assignment,allow_main_vector)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s
        logical,intent(in),optional::allow_function_assignment,allow_main_assignment,allow_own_saved_assignment,allow_main_vector
        logical::allow_assignment
        allow_assignment=.false.
        if(present(allow_function_assignment))allow_assignment=allow_function_assignment
        if(s<1.or.s>p%prog%ns) return
        if(statement_function_slot(p%prog,s)>0)then
            call error(p,'Statement function name is not a writable data variable');return
        end if
        if(p%prog%symbols(s)%is_associate.and..not.any(associate_binding_mode(p%prog,s)==[2,4]))then
            call error(p,'ASSOCIATE names are read-only in this subset');return
        end if
        if(p%scope<=0) return
        if(p%prog%symbols(s)%is_parameter) return
        if(p%prog%symbols(s)%scope==0.and.p%prog%procedures(p%scope)%main_host)then
            if(present(allow_main_vector))then
                if(allow_main_vector)return
            end if
            if(present(allow_main_assignment))then
                if(allow_main_assignment.and.host_symbol_visible(p%prog,s,p%scope).and. &
                   p%prog%symbols(s)%rank==0.and.p%prog%procedures(p%scope)%is_subroutine.and. &
                   .not.p%prog%procedures(p%scope)%is_pure.and..not.p%prog%procedures(p%scope)%is_elemental) return
            end if
            call error(p,'Main host writes require a direct scalar assignment in an impure subroutine');return
        end if
        if(p%prog%symbols(s)%scope>0.and.p%prog%symbols(s)%scope/=p%scope) then
            if(.not.host_symbol_visible(p%prog,s,p%scope)) then
                call error(p,'Unsupported internal procedure host capture');return
            end if
            if(p%prog%procedures(p%scope)%is_pure.or.(.not.p%prog%procedures(p%scope)%is_subroutine.and. &
               .not.p%prog%procedures(p%scope)%has_impure_prefix)) &
                call error(p,'Host writes inside ordinary functions or PURE procedures are unsupported')
            return
        end if
        if(p%prog%symbols(s)%scope>=0.and..not.p%prog%symbols(s)%is_saved) return
        if(p%prog%symbols(s)%is_saved) then
            if(present(allow_own_saved_assignment))then
                if(allow_own_saved_assignment)return
            end if
            if(p%prog%procedures(p%scope)%is_pure.or.(.not.p%prog%procedures(p%scope)%is_subroutine.and. &
               .not.p%prog%procedures(p%scope)%has_impure_prefix)) &
                call error(p,'SAVE state writes inside ordinary functions or PURE procedures are unsupported')
            return
        end if
        if(p%prog%procedures(p%scope)%is_pure) &
            call error(p,'PURE/SIMPLE procedure cannot modify module data')
        if(.not.p%prog%procedures(p%scope)%is_subroutine.and. &
           .not.p%prog%procedures(p%scope)%has_impure_prefix.and..not.allow_assignment) &
            call error(p,'Mutable module writes inside ordinary functions are unsupported')
    end subroutine
    integer function emit(p,ins) result(index)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(in)::ins
        type(instruction_t)::scoped_ins
        index=0
        if(p%diag%code/=0) return
        scoped_ins=ins;scoped_ins%scope=p%scope;scoped_ins%lexical_block=p%lexical_block
        if(module_real_pointer_slot(p%prog,module_write_target(ins)))then
            if(.not.valid_module_real_pointer_write(p%prog,scoped_ins))then
                call fail(p%diag,'Module REAL POINTER writes require its owning ordinary subroutine',ins%line,ins%column)
                return
            end if
        end if
        if(ins%op==op_assign.and.ins%c>0.and.ins%c<=p%prog%ne)then
            associate(target=>p%prog%expressions(ins%c))
            if(target%kind==ex_gather_rows.and.target%typ==ty_logical.and.p%prog%symbols(ins%symbol)%rank==2)then
                if(.not.valid_numeric_selected_axis_scatter(p%prog,scoped_ins,allow_logical_scalar=.true.))then
                    call fail(p%diag,'LOGICAL matrix scatter requires a fixed local matrix, one scalar and one vector subscript, and a scalar LOGICAL RHS', &
                        ins%line,ins%column)
                    return
                end if
            end if
            if(target%kind==ex_gather_rows.and.target%typ/=ty_logical)then
                if(.not.valid_numeric_scatter(p%prog,scoped_ins,check_effects=.false.).and. &
                   .not.valid_numeric_selected_axis_scatter(p%prog,scoped_ins))then
                    if(p%prog%symbols(ins%symbol)%rank==2)then
                        call fail(p%diag,'Matrix vector scatter assignment is unsupported except owned fixed INTEGER/REAL A(:,columns) with scalar RHS or a scalar/vector axis pair with vector RHS', &
                            ins%line,ins%column)
                    else
                        call fail(p%diag,'Vector scatter requires an owned rank-one INTEGER or REAL destination or a writable rank-one assumed-shape numeric dummy, and bounded operands', &
                            ins%line,ins%column)
                    end if
                    return
                end if
            end if
            end associate
        end if
        if(valid_saved_fixed_vector(p%prog,module_write_target(ins)).or. &
           valid_saved_fixed_matrix(p%prog,module_write_target(ins)))then
            if(.not.valid_saved_vector_cell_store(p%prog,scoped_ins).and. &
               .not.valid_saved_vector_section_store(p%prog,scoped_ins).and. &
               .not.valid_saved_matrix_section_fill(p%prog,scoped_ins).and. &
               .not.valid_saved_matrix_where_store(p%prog,scoped_ins,p%where_assignment_mask))then
                call fail(p%diag,'Saved vector writes require a direct scalar element assignment',ins%line,ins%column)
                return
            end if
        end if
        if(.not.contained_real_write(p%prog,scoped_ins).and..not.lexical_scratch_write(p%prog,scoped_ins).and. &
           .not.scoped_path_release_member(p%prog,scoped_ins)) &
        call check_module_write(p,module_write_target(ins),valid_function_module_assignment(p%prog,scoped_ins,p%scope), &
            allow_main_assignment=(ins%op==op_assign.and.ins%b==0.and.ins%c==0.and.ins%d==0.and. &
                ins%third==0.and.ins%component==0).or.valid_main_host_counted_do(p%prog,scoped_ins), &
            allow_own_saved_assignment=valid_function_own_saved_write(p%prog,scoped_ins,p%scope), &
            allow_main_vector=valid_main_host_vector_result_assignment(p%prog,scoped_ins).or. &
                              valid_main_host_matrix_store(p%prog,scoped_ins))
        if(p%diag%code/=0) return
        if(p%prog%nc==max_instructions) then
            call error(p,'Instruction limit exceeded'); return
        end if
        if(p%prog%nc==size(p%prog%code))then
            call grow_instructions(p)
            if(p%diag%code/=0)return
        end if
        p%prog%nc=p%prog%nc+1
        index=p%prog%nc; p%prog%code(index)=ins
        p%prog%code(index)%scope=p%scope
        p%prog%code(index)%lexical_block=p%lexical_block
    end function

    subroutine type_specification(p,typ,kind,kind_expr,deferred_character,character_kind_expr)
        type(parser_t),intent(inout)::p
        integer,intent(inout)::typ
        integer,intent(out)::kind
        integer,intent(out)::kind_expr
        logical,intent(out),optional::deferred_character
        integer,intent(out),optional::character_kind_expr
        integer::a,selector_slot
        logical::seen_len,seen_kind
        type(value_t)::value
        type(diagnostic_t)::constant_diag
        kind=4;kind_expr=0
        if(present(character_kind_expr))character_kind_expr=0
        if(present(deferred_character)) deferred_character=.false.
        if(peek(p)=='double'.or.peek(p)=='doubleprecision') then
            if(take(p,'double')) then
                call expect(p,'precision')
            else
                p%p=p%p+1
            end if
            kind=8
            if(peek(p)=='('.or.peek(p)=='*') &
                call error(p,'DOUBLE PRECISION does not accept a kind selector')
            return
        end if
        p%p=p%p+1
        if(present(deferred_character)) deferred_character=.false.
        if(typ==ty_derived_base) then
            call expect(p,'(')
            if(peek(p)=='*'.and.p%tokens(p%p-2)%text=='class')then
                call error(p,'CLASS(*) is unsupported: unlimited polymorphism is not implemented');return
            end if
            a=find_derived(p,peek(p))
            if(a==0) then
                call error(p,'Unknown or inaccessible derived type: '//peek(p)); return
            end if
            typ=ty_derived_base+a; p%p=p%p+1; call expect(p,')'); return
        end if
        if(typ==ty_character.and.peek(p)=='*')then
            ! Obsolescent CHAR-selector spelling. A bare digit-string is
            ! the whole length selector, not the start of another expression.
            p%p=p%p+1
            if(p%tokens(p%p)%kind/=tk_integer.or.verify(peek(p),'0123456789')/=0)then
                call error(p,'Legacy CHARACTER*n requires an unsigned decimal length; use CHARACTER(LEN=...) otherwise')
                return
            end if
            a=primary(p)
            if(p%diag%code/=0)return
            if(p%prog%expressions(a)%value%i>65536_int64)then
                call error(p,'CHARACTER length limit: outside supported range (0:65536)');return
            end if
            kind_expr=a
            kind=int(p%prog%expressions(a)%value%i)
            return
        end if
        if(.not.take(p,'(')) then
            if(typ==ty_character) kind=1
            return
        end if
        if(typ==ty_character) then
            kind=1;seen_len=.false.;seen_kind=.false.
            do
                selector_slot=1
                if(peek(p)=='kind'.and.p%tokens(p%p+1)%text=='=')then
                    selector_slot=2;p%p=p%p+2
                else if(peek(p)=='len'.and.p%tokens(p%p+1)%text=='=')then
                    p%p=p%p+2
                else if(seen_len.or.seen_kind)then
                    call error(p,'Subsequent CHARACTER selectors must be named');return
                end if
                if(selector_slot==2)then
                    if(.not.present(character_kind_expr))then
                        call error(p,'Explicit CHARACTER KIND unsupported in this declaration context');return
                    end if
                    if(seen_kind)then
                        call error(p,'Duplicate CHARACTER KIND');return
                    end if
                    seen_kind=.true.;a=expression(p,0)
                    if(p%diag%code/=0)return
                    if(p%prog%expressions(a)%typ/=ty_integer.or.p%prog%expressions(a)%rank/=0)then
                        call error(p,'CHARACTER KIND requires scalar INTEGER constant');return
                    end if
                    if(.not.valid_boz_kind_selector(p%prog,a))then
                        call error(p,'CHARACTER KIND exceeds supported scalar constant subset');return
                    end if
                    call require_constant(p,a,'CHARACTER KIND requires constant expression')
                    if(p%diag%code/=0)return
                    call evaluate_constant(p%prog,a,value,p%diag)
                    if(p%diag%code/=0)return
                    if(value%i/=1)then
                        call error(p,'Only default CHARACTER KIND=1 is supported');return
                    end if
                    character_kind_expr=a
                else
                    if(seen_len)then
                        call error(p,'Duplicate CHARACTER LEN');return
                    end if
                    seen_len=.true.;kind=-1
            if(take(p,':')) then
                if(.not.present(deferred_character)) then
                    call error(p,'Deferred CHARACTER length requires an ALLOCATABLE declaration');return
                end if
                deferred_character=.true.
            else if(.not.take(p,'*')) then
                a=expression(p,0)
                if(p%diag%code/=0) return
                if(p%prog%expressions(a)%rank/=0.or.p%prog%expressions(a)%typ/=ty_integer) then
                    call error(p,'CHARACTER LEN requires scalar INTEGER');return
                end if
                kind_expr=a
                call require_constant(p,a,'CHARACTER LEN requires a constant or supported specification expression')
                if(p%diag%code/=0) then
                    constant_diag=p%diag;p%diag=diagnostic_t()
                    if(.not.valid_automatic_bound(p%prog,a,p%scope)) then
                        p%diag=constant_diag;return
                    end if
                else
                    call evaluate_constant(p%prog,a,value,p%diag)
                    if(p%diag%code/=0) return
                    if(value%i>65536_int64) then
                        call error(p,'CHARACTER length limit: outside supported range (0:65536)');return
                    end if
                    kind=int(max(0_int64,value%i))
                end if
            end if
                end if
                if(.not.take(p,','))exit
            end do
            call expect(p,')');return
        end if
        if(typ==ty_logical)then
            ! Keep the existing default LOGICAL representation. This is
            ! only a spelling for the same kind, not a numeric-kind family.
            if(peek(p)=='kind'.and.p%tokens(p%p+1)%text=='=')p%p=p%p+2
            a=expression(p,0)
            if(p%diag%code/=0)return
            associate(e=>p%prog%expressions(a))
            if(e%typ/=ty_integer.or.e%rank/=0.or.e%parenthesized.or. &
               (e%kind/=ex_literal.and.e%kind/=ex_variable.and.(e%kind/=ex_call.or.e%op/='kind')))then
                call error(p,'LOGICAL kind selector requires a scalar INTEGER constant for default kind 4');return
            end if
            end associate
            call require_constant(p,a,'LOGICAL kind selector requires a scalar INTEGER constant for default kind 4')
            if(p%diag%code/=0)return
            call evaluate_constant(p%prog,a,value,p%diag)
            if(p%diag%code/=0)return
            if(value%tag/=ty_integer.or.value%i/=4_int64)then
                call error(p,'Only default LOGICAL kind 4 is supported');return
            end if
            kind_expr=a
            call expect(p,')')
            return
        end if
        if(typ/=ty_real.and.typ/=ty_integer.and.typ/=ty_complex) then
            call error(p,'Kind selectors are supported only for INTEGER, REAL, COMPLEX and default LOGICAL'); return
        end if
        if(peek(p)=='kind'.and.p%tokens(p%p+1)%text=='=') then
            p%p=p%p+2
        end if
        a=expression(p,0)
        if(p%diag%code/=0) return
        if(p%prog%expressions(a)%typ/=ty_integer.or.p%prog%expressions(a)%rank/=0) then
            call error(p,kind_family(typ)//' kind must be a scalar INTEGER constant expression');return
        end if
        if(p%prog%expressions(a)%kind/=ex_literal.and.p%prog%expressions(a)%kind/=ex_variable) then
            if(p%prog%expressions(a)%kind/=ex_call.or.(p%prog%expressions(a)%op/='kind'.and.p%prog%expressions(a)%op/='selected_int_kind'.and. &
                p%prog%expressions(a)%op/='selected_real_kind')) then
                call error(p,kind_family(typ)//' kind selector supports an integer literal, named parameter or supported kind inquiry');return
            end if
        end if
        call require_constant(p,a,kind_family(typ)//' kind must be a scalar INTEGER constant expression')
        if(p%diag%code/=0) return
        call evaluate_constant(p%prog,a,value,p%diag)
        if(p%diag%code/=0) return
        kind_expr=a
        call expect(p,')')
        if(value%i/=4_int64.and.value%i/=8_int64)then
            call error(p,'Only '//kind_family(typ)//' kinds 4 and 8 are supported');return
        end if
        kind=int(value%i)
    end subroutine
    pure function kind_family(typ) result(name)
        integer,intent(in)::typ
        character(:),allocatable::name
        select case(typ)
        case(ty_integer);name='INTEGER'
        case(ty_real);name='REAL'
        case(ty_complex);name='COMPLEX'
        case default;name='Unknown type'
        end select
    end function
    subroutine declaration(p,typ,module_save_mode,procedure_result_name,legacy_external_formals,procedure_formals)
        type(parser_t),intent(inout)::p
        integer,intent(in)::typ
        ! Only module_specification supplies this state:
        ! 0 = neither syntax, 1 = bare statement, 2 = explicit attribute(s).
        integer,intent(inout),optional::module_save_mode
        character(*),intent(in),optional::procedure_result_name,legacy_external_formals(:),procedure_formals(:)
        integer::s,e,j,line,col,start_expr,rkind,m,n,dummy_intent,kind_expr,char_kind_expr,dtype,charlen,entity_charlen,dim_start,dim_end,nesting,saved_pos
        integer(int64)::initializer_dims(3),inferred_lower,inferred_upper
        integer::inferred_extent,inferred_lower_expr
        logical::implied_parameter,first_entity,legacy_vector,legacy_assumed_char,legacy_shape
        logical::has_attributes,has_double_colon,target_attribute,pointer_attribute,save_attribute,saved_initializer
        logical::explicit_result_candidate,mixed_local_candidate,pointer_initializer,potential_pointer_result,character_owner,size_formal
        logical::parameter_attribute,has_initializer,dummy_attribute,public_attribute,private_attribute,is_class,optional_attribute,declarator_shape,allocatable_attribute,deferred_character
        character(:),allocatable::name
        type(instruction_t)::ins
        type(expr_t)::null_expr
        type(value_t)::constant
        type(value_t),allocatable::constants(:)
        dtype=typ;is_class=peek(p)=='class'
        call type_specification(p,dtype,rkind,kind_expr,deferred_character,char_kind_expr)
        charlen=-1
        if(typ==ty_character) then
            charlen=rkind;rkind=4
        end if
        dummy_intent=0; optional_attribute=.false.;allocatable_attribute=.false.;dim_start=0;dim_end=0
        parameter_attribute=.false.; dummy_attribute=.false.; public_attribute=.false.; private_attribute=.false.
        has_attributes=.false.;target_attribute=.false.;pointer_attribute=.false.;save_attribute=.false.
        do while(take(p,','))
            has_attributes=.true.
            if(take(p,'parameter')) then
                parameter_attribute=.true.
            else if(take(p,'save')) then
                if(present(module_save_mode))then
                    if(module_save_mode==1)then
                        call error(p,'Bare module SAVE cannot be combined with explicit SAVE attributes');return
                    end if
                    module_save_mode=2
                end if
                if(save_attribute) call error(p,'Repeated SAVE attribute')
                save_attribute=.true.
            else if(take(p,'pointer')) then
                if(pointer_attribute) call error(p,'Repeated POINTER attribute')
                pointer_attribute=.true.
            else if(take(p,'target')) then
                if(target_attribute) call error(p,'Repeated TARGET attribute')
                target_attribute=.true.
            else if(take(p,'allocatable')) then
                if(allocatable_attribute) call error(p,'Repeated ALLOCATABLE attribute')
                allocatable_attribute=.true.
            else if(take(p,'dimension')) then
                if(dim_start/=0) then
                    call error(p,'Repeated DIMENSION attribute');return
                end if
                call expect(p,'(');dim_start=p%p;nesting=1
                do while(p%diag%code==0.and.nesting>0)
                    if(p%tokens(p%p)%kind==tk_eol.or.p%tokens(p%p)%kind==tk_eof) then
                        call error(p,'Unterminated DIMENSION attribute');return
                    end if
                    if(peek(p)=='(') nesting=nesting+1
                    if(peek(p)==')') nesting=nesting-1
                    p%p=p%p+1
                end do
                dim_end=p%p
            else if(take(p,'optional')) then
                if(optional_attribute) call error(p,'Repeated OPTIONAL attribute')
                optional_attribute=.true.
            else if(take(p,'intent')) then
                if(dummy_attribute) then
                    call error(p,'Repeated or conflicting INTENT attributes are unsupported'); return
                end if
                if(p%scope<=0) call error(p,'INTENT is only supported on procedure dummy arguments')
                call expect(p,'(')
                if(take(p,'in')) then
                    dummy_intent=1
                    ! IN OUT is the permitted two-word spelling of INOUT.
                    ! Only consume the complete second keyword, not arbitrary
                    ! fragments or separators within an intent specification.
                    if(take(p,'out')) dummy_intent=3
                else if(take(p,'out')) then
                    dummy_intent=2
                else if(take(p,'inout')) then
                    dummy_intent=3
                else
                    call error(p,'Expected IN, OUT or INOUT intent')
                end if
                call expect(p,')'); dummy_attribute=.true.
            else if(take(p,'public')) then
                if(p%scope>=0) call error(p,'PUBLIC declaration requires module scope')
                public_attribute=.true.
            else if(take(p,'private')) then
                if(p%scope>=0) call error(p,'PRIVATE declaration requires module scope')
                private_attribute=.true.
            else
                call error(p,'Unsupported declaration attribute')
            end if
        end do
        if(p%scope>0.and.dummy_attribute.and.dummy_intent/=1)then
            associate(proc=>p%prog%procedures(p%scope))
            if(.not.proc%is_subroutine)then
                if(.not.(standalone_external_procedure(proc).and.dtype==ty_real.and. &
                   ((optional_attribute.and.dummy_intent==2).or.(.not.optional_attribute.and.dummy_intent==3)).and. &
                   .not.pointer_attribute.and..not.allocatable_attribute.and..not.target_attribute).and. &
                   .not.(standalone_external_procedure(proc).and.any(dtype==[ty_integer,ty_real]).and. &
                   any(dummy_intent==[2,3]).and..not.optional_attribute.and..not.pointer_attribute.and. &
                   .not.allocatable_attribute.and..not.target_attribute))then
                    call error(p,'Function dummy arguments must have INTENT(IN) or checked omitted OPTIONAL OUT');return
                end if
            end if
            end associate
        end if
        if(save_attribute) then
            if(parameter_attribute.or.dummy_attribute.or.optional_attribute.or. &
               (pointer_attribute.and..not.(p%scope<0.and.dtype==ty_integer.and.rkind==4)).or. &
               target_attribute.or.is_class.or. &
               (allocatable_attribute.and.( &
                (p%scope>0.and.dtype/=ty_real).or. &
                (dtype/=ty_real.and.dtype/=ty_integer.and.dtype/=ty_logical.and.dtype/=ty_character)))) &
                call error(p,'SAVE requires supported intrinsic storage without TARGET, POINTER, or dummy association')
        end if
        ! Main-program objects already retain storage for this execution. SAVE
        ! is accepted there without using the separate procedure-local store.
        if(save_attribute.and.p%scope==0.and.(dtype<ty_integer.or.dtype>ty_complex)) &
            call error(p,'Main-program SAVE supports initialized intrinsic objects only')
        potential_pointer_result=.false.
        character_owner=dtype==ty_character.and.charlen==1.and.char_kind_expr==0.and..not.deferred_character.and. &
                        .not.save_attribute.and.p%lexical_block==0
        if(pointer_attribute) then
            if(present(procedure_result_name).and.p%scope>0.and.(dtype==ty_integer.or.dtype==ty_real.or.character_owner)) &
                potential_pointer_result=p%lexical_block==0.and. &
                    p%prog%procedures(p%scope)%module_id>0.and..not.p%prog%procedures(p%scope)%is_subroutine
            if((p%scope<0.and..not.(dtype==ty_integer.and.rkind==4).and.dtype/=ty_real).or. &
               parameter_attribute.or.allocatable_attribute.or.target_attribute.or.is_class.or. &
               (.not.is_derived_type(dtype).and.dtype/=ty_integer.and.dtype/=ty_real.and..not.character_owner.and. &
                (dtype/=ty_logical.or.rkind/=4.or.dummy_attribute.or.save_attribute.or.p%lexical_block/=0).and. &
                dtype/=ty_complex)) &
                call error(p,'Unsupported POINTER declaration')
            if(p%scope>0) then
                if(p%prog%procedures(p%scope)%is_elemental.or. &
                   (.not.p%prog%procedures(p%scope)%is_subroutine.and..not.potential_pointer_result.and. &
                    (.not.valid_compound_owning_vector_type(p%prog,dtype-ty_derived_base).or.dummy_attribute))) &
                    call error(p,'POINTER declarations require a non-elemental subroutine or main program')
            end if
        end if
        if(target_attribute) then
            if(parameter_attribute) call error(p,'TARGET cannot be PARAMETER')
            if((.not.is_derived_type(dtype).and.(dtype<ty_integer.or.dtype>ty_complex)).or.is_class) &
                call error(p,'TARGET supports intrinsic objects or required read-only owning scalar records')
        end if
        if(deferred_character.and..not.allocatable_attribute) &
            call error(p,'Deferred CHARACTER length requires ALLOCATABLE')
        if(allocatable_attribute) then
            if(dtype/=ty_integer.and.dtype/=ty_real.and.dtype/=ty_logical.and.dtype/=ty_character.and.dtype/=ty_complex.and. &
               .not.is_derived_type(dtype)) &
                call error(p,'ALLOCATABLE requires a supported intrinsic or record array type')
            if(parameter_attribute) call error(p,'ALLOCATABLE cannot be PARAMETER')
        end if
        if(optional_attribute.and.(p%scope<=0.or..not.dummy_attribute))then
            ! The following distinct pointer ownership role retains the
            ! omission in dummy_intent and is verified after header binding.
            if(p%scope>0.and.p%lexical_block==0.and.pointer_attribute.and.dtype==ty_integer.and.rkind==4)then
                dummy_attribute=.true.
            else if(p%scope>0.and.p%lexical_block==0.and.target_attribute.and.dtype==ty_complex)then
                if(.not.standalone_external_procedure(p%prog%procedures(p%scope)).or. &
                   .not.p%prog%procedures(p%scope)%is_subroutine)then
                    call error(p,'OPTIONAL TARGET without INTENT requires a standalone subroutine');return
                end if
                dummy_attribute=.true.
            else
                call error(p,'OPTIONAL requires a procedure dummy with explicit INTENT');return
            end if
        end if
        if(p%lexical_block>0.and.(public_attribute.or.private_attribute))then
            call error(p,'BLOCK PUBLIC and PRIVATE attributes are unsupported');return
        end if
        if(public_attribute.and.private_attribute) call error(p,'Conflicting accessibility attributes')
        if(dummy_attribute.and.parameter_attribute) call error(p,'A dummy argument cannot be PARAMETER')
        if(p%scope<0.and.is_derived_type(dtype).and..not.parameter_attribute) &
            call error(p,'Mutable module data supports intrinsic types only')
        if(typ==ty_character.and.charlen<0.and.kind_expr>0) then
            if(parameter_attribute.or.(dummy_attribute.and. &
               (.not.allocatable_attribute.or.(optional_attribute.and.dummy_intent/=2)))) &
                call error(p,'Runtime CHARACTER length requires a local, result or supported ALLOCATABLE array dummy')
            ! OPTIONAL OUT is provisionally accepted until its rank and exact
            ! required LEN operand are checked against the finished dummy list.
        end if
        if(is_class.and.(p%scope<=0.or..not.dummy_attribute)) &
            call error(p,'CLASS is supported only for scalar dummy arguments')
        if(is_class.and.p%scope>0.and.dummy_intent==2) then
            if(p%prog%procedures(p%scope)%is_pure) &
                call error(p,'PURE procedures cannot have polymorphic INTENT(OUT) dummies')
        end if
        has_double_colon=take(p,'::')
        if(has_attributes.and..not.has_double_colon) then
            call error(p,'Declaration attributes require ::');return
        end if
        first_entity=.true.
        do while(p%diag%code==0)
            if(p%tokens(p%p)%kind/=tk_name) then
                call error(p,'Expected declaration name'); return
            end if
            name=peek(p); line=p%tokens(p%p)%line; col=p%tokens(p%p)%column
            entity_charlen=charlen
            if(typ==ty_character.and.charlen<0.and.kind_expr==0.and. &
               .not.(dummy_attribute.or.parameter_attribute.or.deferred_character))then
                legacy_assumed_char=.false.
                if(present(procedure_formals))then
                    if(.not.has_attributes.and.char_kind_expr==0.and.p%lexical_block==0.and. &
                       intentless_scalar_procedure(p%prog,p%scope))legacy_assumed_char=any(procedure_formals==name)
                end if
                if(.not.legacy_assumed_char)then
                    call error(p,'Assumed-length CHARACTER requires a dummy argument or PARAMETER');return
                end if
            end if
            if(p%scope>0.and.p%lexical_block==0)then
                if(procedure_use_symbol(p%prog,p%scope,name)/=0)then
                    call error(p,'Declaration conflicts with a procedure-local USE-associated name');return
                end if
            end if
            if(p%scope<0.and.imported_name(p,name)) then
                call error(p,'Module declaration conflicts with USE-associated name');return
            end if
            if(p%scope==0.and.p%lexical_block==0)then
                if(renamed_use_symbol(p,name)/=0)then
                    call error(p,'Main declaration conflicts with a USE-associated rename or public parameter export');return
                end if
            end if
            if(name==trim(p%prog%name)) then
                call error(p,'A variable cannot have the PROGRAM name'); return
            end if
            size_formal=.false.
            if(name=='size'.and.p%scope>0.and.p%lexical_block==0.and.dtype==ty_integer.and.rkind==4.and. &
               dummy_attribute.and.dummy_intent>=1.and.dim_start==0.and. &
               .not.(save_attribute.or.allocatable_attribute.or.pointer_attribute.or.target_attribute.or.parameter_attribute))then
                if(present(procedure_formals))then
                    if(p%prog%procedures(p%scope)%is_subroutine.and.p%prog%procedures(p%scope)%module_id>0.and. &
                       p%prog%procedures(p%scope)%parent_procedure==0)size_formal=any(procedure_formals=='size')
                end if
            end if
            if(reserved(name).and..not.size_formal) then
                if(.not.contextual_error_declarator(p,name,dtype,rkind,has_attributes).and. &
                   .not.local_scalar_size_declarator(p,name,dtype,rkind,has_attributes).and. &
                   .not.local_vector_size_declarator(p,name,dtype,rkind,dim_start, &
                    parameter_attribute.or.save_attribute.or.pointer_attribute.or.target_attribute.or. &
                    allocatable_attribute.or.optional_attribute.or.dummy_attribute.or.public_attribute.or.private_attribute))then
                    call error(p,'Keyword/intrinsic names are reserved in this prototype'); return
                end if
            end if
            s=find_symbol(p,name)
            if(s/=0) then
                if((p%prog%symbols(s)%scope==p%scope.or.p%scope<=0).and. &
                   p%prog%symbols(s)%lexical_block==p%lexical_block) then
                    call error(p,'Duplicate declaration: '//name); return
                end if
            end if
            s=0
            if(p%pending_constructor_count>0.and.p%scope==0.and.p%lexical_block==0)then
                do j=1,p%prog%ns
                    if(p%pending_constructor_declaration(j)/=p%p)cycle
                    s=j;exit
                end do
            end if
            if(s>0)then
                if(p%prog%symbols(s)%name/=name.or.dtype/=ty_integer.or. &
                   p%prog%symbols(s)%real_kind/=rkind.or.has_attributes)then
                    call error(p,'Constructor implied-DO forward declaration differs');return
                end if
                p%pending_constructor_declaration(s)=0
                p%pending_constructor_count=p%pending_constructor_count-1
            else
                if(p%prog%ns==max_symbols) then
                    call error(p,'Symbol limit exceeded'); return
                end if
                p%prog%ns=p%prog%ns+1; s=p%prog%ns
            end if
            p%prog%symbols(s)=symbol_t(name=name,typ=dtype,line=line,column=col,real_kind=rkind)
            p%prog%symbols(s)%lexical_block=p%lexical_block
            p%prog%symbols(s)%kind_expr=kind_expr
            p%prog%symbols(s)%is_class=is_class
            if(typ==ty_character) then
                p%prog%symbols(s)%deferred_character=deferred_character
                p%prog%symbols(s)%character_len=charlen
                p%prog%symbols(s)%length_expr=kind_expr
                p%prog%symbols(s)%kind_expr=char_kind_expr
            end if
            p%prog%symbols(s)%is_parameter=parameter_attribute
            p%prog%symbols(s)%scope=p%scope; p%prog%symbols(s)%is_dummy=dummy_attribute
            p%prog%symbols(s)%dummy_intent=dummy_intent
            p%prog%symbols(s)%is_optional=optional_attribute
            p%prog%symbols(s)%is_allocatable=allocatable_attribute
            p%prog%symbols(s)%is_target=target_attribute
            p%prog%symbols(s)%is_pointer=pointer_attribute
            if(p%scope<0) then
                m=-p%scope; p%prog%symbols(s)%is_public=.not.p%prog%module_private(m)
                if(public_attribute) then
                    n=p%n_public(m)+1; p%n_public(m)=n
                    if(n>max_access_names) then
                        call error(p,'Accessibility name limit exceeded'); return
                    end if
                    p%public_names(n,m)=name
                else if(private_attribute) then
                    n=p%n_private(m)+1; p%n_private(m)=n
                    if(n>max_access_names) then
                        call error(p,'Accessibility name limit exceeded'); return
                    end if
                    p%private_names(n,m)=name
                end if
            end if
            p%p=p%p+1
            saved_pos=0
            if(peek(p)=='('.and.dim_start/=0) then
                ! Entity array-spec overrides DIMENSION, but the attribute must
                ! itself remain valid even when every entity supplies a shape.
                block
                    type(symbol_t)::base_symbol
                    integer::entity_pos
                    base_symbol=p%prog%symbols(s);entity_pos=p%p;p%p=dim_start
                    ! An overridden attribute may legally use deferred colons
                    ! even when this entity has an explicit array-spec.
                    call dummy_shape(p,s)
                    if(p%diag%code==0.and.p%p/=dim_end)call error(p,'Invalid DIMENSION attribute')
                    if(p%diag%code/=0)return
                    p%prog%symbols(s)=base_symbol;p%p=entity_pos
                end block
            end if
            if(peek(p)/='('.and.dim_start/=0) then
                saved_pos=p%p;p%p=dim_start
            end if
            declarator_shape=saved_pos/=0
            if(.not.declarator_shape) declarator_shape=take(p,'(')
            implied_parameter=.false.;legacy_vector=.false.;legacy_shape=.false.
            if(declarator_shape) then
                if(present(procedure_formals).and..not.has_attributes.and.p%lexical_block==0.and. &
                   legacy_explicit_payload_type(dtype,rkind,3)) &
                    legacy_shape=mark_legacy_assumed_shape(p,s,procedure_formals)
                if(present(legacy_external_formals).and..not.has_attributes.and.p%lexical_block==0.and. &
                   legacy_explicit_payload_type(dtype,rkind,3))then
                    if(any(legacy_external_formals==name))then
                        legacy_vector=mark_legacy_external_explicit_prefix(p,s,legacy_external_formals)
                        if(p%diag%code/=0)return
                    end if
                end if
                if(present(procedure_formals).and..not.has_attributes.and..not.legacy_vector.and..not.legacy_shape)then
                    if(p%lexical_block==0.and.module_explicit_subroutine(p%prog,p%scope))then
                        if(any(procedure_formals==name))then
                            legacy_vector=mark_legacy_external_explicit_prefix(p,s,procedure_formals)
                            if(p%diag%code/=0)return
                        end if
                    end if
                end if
                if(present(procedure_formals).and..not.legacy_vector.and..not.legacy_shape.and. &
                   .not.(dummy_attribute.or.allocatable_attribute.or.pointer_attribute.or.target_attribute.or. &
                         optional_attribute.or.save_attribute.or.parameter_attribute.or.is_class).and. &
                   (dtype==ty_integer.or.dtype==ty_real))then
                    if(any(procedure_formals==name).and.p%tokens(p%p)%text=='*'.and.p%tokens(p%p+1)%text==')')then
                        p%prog%symbols(s)%is_dummy=.true.
                        p%prog%symbols(s)%intentless_vector=.true.
                        legacy_vector=.true.
                    end if
                end if
                if(.not.legacy_vector.and..not.legacy_shape.and.present(procedure_formals).and. &
                   .not.(dummy_attribute.or.allocatable_attribute.or.pointer_attribute.or.target_attribute.or. &
                         optional_attribute.or.save_attribute.or.parameter_attribute.or.is_class).and. &
                   dtype>=ty_integer.and.dtype<=ty_complex)then
                    if(any(procedure_formals==name).and.explicit_function_array_spec(p))then
                        p%prog%symbols(s)%readonly_explicit_function=.true.
                        p%prog%symbols(s)%is_dummy=.true.
                        p%prog%symbols(s)%intentless_vector=.true.
                        legacy_vector=.true.
                    end if
                end if
                if(parameter_attribute.and.p%scope==0.and.p%lexical_block==0.and.dim_start==0.and. &
                   .not.(dummy_attribute.or.allocatable_attribute.or.pointer_attribute.or.target_attribute.or. &
                         optional_attribute.or.save_attribute.or.is_class.or.public_attribute.or.private_attribute).and. &
                   (dtype==ty_integer.or.dtype==ty_real.or.dtype==ty_logical)) &
                    implied_parameter=implied_parameter_spec(p)
                if(implied_parameter)then
                    if(.not.first_entity)then
                        call error(p,'Implied-shape PARAMETER requires one declaration entity');return
                    end if
                    inferred_lower_expr=0
                    if(peek(p)/='*')then
                        inferred_lower_expr=expression(p,0)
                        call expect(p,':')
                    end if
                    call expect(p,'*');call expect(p,')')
                    if(p%diag%code/=0)return
                    if(.not.implied_parameter_lower_literal(p%prog,inferred_lower_expr,inferred_lower))then
                        call error(p,'Implied-shape lower bound must be a supported signed INTEGER literal');return
                    end if
                    p%prog%symbols(s)%rank=1
                    p%prog%symbols(s)%is_implied_shape_parameter=.true.
                    p%prog%symbols(s)%lower_expr=inferred_lower_expr
                    p%prog%symbols(s)%lower_bound=inferred_lower
                    p%prog%symbols(s)%upper_bound=inferred_lower-1_int64
                else if(allocatable_attribute.or.pointer_attribute) then
                    call deferred_shape(p,s)
                else if(dummy_attribute.or.legacy_vector.or.legacy_shape) then
                    call dummy_shape(p,s)
                    if(p%diag%code/=0)return
                    if(legacy_shape)then
                        if(.not.valid_intentless_assumed_shape_dummy(p%prog,s,require_slot=.false.))then
                            call error(p,'Omitted INTENT assumed shape requires a plain rank-two/three intrinsic formal');return
                        end if
                    end if
                else
                    if(present(procedure_result_name))then
                        if(p%scope>0.and.name==procedure_result_name.and..not.is_class.and. &
                           .not.(save_attribute.or.target_attribute.or.parameter_attribute))then
                            if(valid_record_array_leaf_type(p%prog,dtype-ty_derived_base).and. &
                               .not.type_has_nested_scalar_components(p%prog,dtype-ty_derived_base).and. &
                               p%prog%procedures(p%scope)%is_pure.and..not.p%prog%procedures(p%scope)%is_elemental) &
                                p%pending_flat_result_shape=s
                            if(dtype==ty_logical)p%pending_flat_result_shape=s
                        end if
                    end if
                    if(present(legacy_external_formals).and..not.has_attributes.and.p%diag%code==0) &
                        call mark_early_legacy_scratch_bounds(p,s,legacy_external_formals)
                    if(p%diag%code==0) call array_shape(p,s)
                end if
                if(saved_pos/=0) then
                    if(p%diag%code==0.and.p%p/=dim_end) call error(p,'Invalid DIMENSION attribute')
                    p%p=saved_pos
                end if
            end if
            if(p%diag%code/=0) return
            if(dtype==ty_character.and.peek(p)=='*')then
                p%p=p%p+1
                if(charlen<0.or.allocatable_attribute.or.pointer_attribute.or.parameter_attribute.or. &
                   p%tokens(p%p)%kind/=tk_integer)then
                    call error(p,'Entity CHARACTER length requires a fixed unsigned decimal literal');return
                end if
                block
                    type(expr_t)::literal
                    integer::i,st
                    integer(int64)::count
                    character(:),allocatable::digits
                    digits=peek(p)
                    do i=1,len(digits)
                        if(.not.digit(digits(i:i)))then
                            call error(p,'Entity CHARACTER length requires an unsigned decimal literal');return
                        end if
                    end do
                    count=-1
                    read(digits,*,iostat=st)count
                    if(st/=0.or.count<0.or.count>65536)then
                        call error(p,'Entity CHARACTER length is outside 0:65536');return
                    end if
                    literal=expr_t(kind=ex_literal,typ=ty_integer,real_kind=4, &
                        line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    literal%value=value_t(tag=ty_integer,real_kind=4,i=count)
                    p%prog%symbols(s)%length_expr=add_expr(p,literal)
                    p%prog%symbols(s)%character_len=int(count)
                    p%p=p%p+1
                end block
            end if
            if(is_derived_type(dtype)) then
                if(pointer_attribute.and.p%scope>0)then
                    if(.not.p%prog%procedures(p%scope)%is_subroutine)then
                        if(present(procedure_result_name))then
                            if(name==procedure_result_name)then
                                call error(p,'Compound function POINTER view cannot be the result');return
                            end if
                        end if
                        if(.not.valid_compound_function_view_local(p%prog,s,p%scope,declaring=.true.))then
                            call error(p,'Function POINTER requires a private compound TARGET view and distinct input/RESULT roles');return
                        end if
                    end if
                end if
                explicit_result_candidate=.false.
                if(present(procedure_result_name))then
                    if(p%scope>0.and.name==procedure_result_name.and..not.save_attribute) &
                        explicit_result_candidate=valid_compound_allocatable_result(p%prog,s,p%scope,require_membership=.false.)
                end if
                if(target_attribute)then
                    if(.not.explicit_result_candidate.and..not.valid_readonly_owned_target_dummy(p%prog,s,require_membership=.false.).and. &
                       .not.valid_compound_owning_target_dummy(p%prog,s,require_membership=.false.).and. &
                       .not.valid_series_target_dummy(p%prog,s,require_membership=.false.).and. &
                       .not.valid_series_explicit_out_dummy(p%prog,s,require_membership=.false.).and. &
                       .not.valid_pending_compound_series_out(p%prog,s))then
                        call error(p,'Derived TARGET requires a supported scalar owning TYPE INTENT(IN) dummy');return
                    end if
                end if
                if(pointer_attribute)then
                    if(.not.valid_readonly_owned_view_variable(p%prog,s,p%scope).and..not.valid_main_owned_record_pointer(p%prog,s).and. &
                       .not.valid_series_view_local(p%prog,s,p%scope))then
                        call error(p,'Derived POINTER requires a private rank-one read-only record view');return
                    end if
                end if
                if(present(procedure_result_name))then
                    if(p%scope>0.and.name==procedure_result_name.and..not.save_attribute) &
                        explicit_result_candidate=explicit_result_candidate.or.valid_intrinsic_owning_result_array(p%prog,s,p%scope,require_membership=.false.)
                end if
                if(type_has_array_components(p%prog,dtype-ty_derived_base))then
                    if(p%prog%symbols(s)%rank/=0.or.allocatable_attribute.or.pointer_attribute.or.optional_attribute.or.parameter_attribute)then
                        if(.not.valid_assumed_shape_record_dummy(p%prog,s).and. &
                           .not.explicit_result_candidate.and. &
                           .not.valid_series_view_local(p%prog,s,p%scope).and. &
                           .not.valid_intrinsic_owning_writable_dummy(p%prog,s,require_membership=.false.).and. &
                           .not.valid_local_intrinsic_owning_array(p%prog,s,p%scope).and. &
                           .not.valid_local_compound_owning_vector(p%prog,s,p%scope).and. &
                           .not.valid_optional_owning_scalar_dummy(p%prog,s,require_membership=.false.).and. &
                           .not.valid_intrinsic_owning_writable_dummy(p%prog,s,require_membership=.false.))then
                            if(.not.valid_series_explicit_out_dummy(p%prog,s,require_membership=.false.).and. &
                               .not.valid_pending_compound_series_out(p%prog,s))then
                                call error(p,'Types with array components require a nonoptional scalar record owner or a supported rank-one record vector');return
                            end if
                        end if
                    end if
                end if
                if(allocatable_attribute) then
                    if(p%prog%symbols(s)%rank/=1.or.is_class.or.optional_attribute.or. &
                       (dummy_attribute.and.dummy_intent==1).or. &
                       (dummy_attribute.and.(valid_named_record_array_type(p%prog,dtype-ty_derived_base).or. &
                        type_has_nested_scalar_components(p%prog,dtype-ty_derived_base)))) then
                        if((.not.valid_optional_intrinsic_owning_out_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_local_flat_record_matrix(p%prog,s,p%scope).and. &
                            .not.valid_flat_record_matrix_writable_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_structured_record_vector_out_dummy(p%prog,s,require_membership=.false.)).or.save_attribute)then
                            call error(p,'Derived allocatables require supported rank-one storage, private flat rank-two storage or required rank-two INTENT(OUT/INOUT)');return
                        end if
                    end if
                else if(p%prog%symbols(s)%rank/=0.and..not.pointer_attribute) then
                    if(.not.dummy_attribute)then
                        explicit_result_candidate=.false.
                        mixed_local_candidate=valid_local_fixed_mixed_record_vector(p%prog,s,p%scope,require_membership=.false.)
                        if(present(procedure_result_name))then
                            if(p%scope>0.and.name==procedure_result_name)then
                                mixed_local_candidate=.false.
                                if(.not.save_attribute)then
                                    explicit_result_candidate=valid_explicit_record_result_shape(p%prog,s,p%scope,require_membership=.false.)
                                    if(p%pending_flat_result_shape==s) &
                                        explicit_result_candidate=explicit_result_candidate.or.pending_flat_result_bound(p,s)
                                end if
                            end if
                        end if
                        if(.not.explicit_result_candidate.and..not.mixed_local_candidate.and. &
                           .not.valid_local_flat_record_fixed_for_optional_out(p%prog,s,p%scope).and. &
                           .not.valid_local_automatic_flat_record_vector(p%prog,s,p%scope,require_membership=.false.))then
                            call error(p,'Fixed derived type array requires bounded rank-one flat local storage, a supported mixed record vector or explicit-shape RESULT');return
                        end if
                    else if(.not.valid_assumed_shape_record_dummy(p%prog,s).and. &
                            .not.valid_intrinsic_owning_writable_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_explicit_flat_record_input(p%prog,s,require_membership=.false.).and. &
                            .not.valid_flat_record_matrix_assumed_out_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_required_plain_record_vector_out_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_series_explicit_out_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_pending_compound_series_out(p%prog,s).and. &
                            .not.valid_mixed_record_inout_dummy(p%prog,s,require_membership=.false.).and. &
                            .not.valid_optional_flat_record_out_dummy(p%prog,s,require_membership=.false.))then
                        call error(p,'Derived array dummy requires supported read-only TYPE or a bounded writable record vector');return
                    end if
                else if(parameter_attribute) then
                    if(p%lexical_block/=0.or..not.valid_record_array_element_type(p%prog,dtype-ty_derived_base))then
                        call error(p,'Derived PARAMETER requires a flat scalar INTEGER, REAL or LOGICAL record or one bounded nested level');return
                    end if
                end if
            end if
            p%pending_flat_result_shape=0
            if(optional_attribute.and.(dtype<ty_integer.or.dtype>ty_complex)) then
                if(p%prog%symbols(s)%rank==0.and.type_has_nested_scalar_components(p%prog,dtype-ty_derived_base))then
                    if(.not.valid_optional_nested_record_dummy(p%prog,s,require_membership=.false.))then
                        call error(p,'OPTIONAL nested record requires a bounded scalar TYPE INTENT(IN) dummy');return
                    end if
                end if
                if(.not.valid_optional_derived_dummy(p%prog%symbols(s)).and. &
                   .not.valid_optional_assumed_shape_record_dummy(p%prog,s,require_membership=.false.).and. &
                   .not.valid_optional_flat_record_out_dummy(p%prog,s,require_membership=.false.).and. &
                   .not.valid_optional_intrinsic_owning_out_dummy(p%prog,s,require_membership=.false.))then
                    call error(p,'OPTIONAL derived dummies require a supported read-only scalar or rank-one TYPE, or flat TYPE INTENT(OUT)');return
                end if
            end if
            if(pointer_attribute.and.p%prog%symbols(s)%rank/=1.and..not.valid_series_view_local(p%prog,s,p%scope)) then
                if(.not.valid_main_numeric_pointer_owner(p%prog,s).and. &
                   .not.module_numeric_owner_slot(p%prog,s).and. &
                   .not.valid_provisional_numeric_pointer_slot(p%prog,s,p%scope))then
                    call error(p,'POINTER requires rank-one storage or a private rank-two numeric owner');return
                end if
            end if
            if(pointer_attribute.and.p%scope<0.and..not.module_numeric_owner_slot(p%prog,s))then
                call error(p,'Module POINTER requires default INTEGER or REAL deferred rank-one or rank-two storage');return
            end if
            if(pointer_attribute.and.dtype==ty_character)then
                if(p%scope==0)then
                    if(.not.valid_main_numeric_pointer_owner(p%prog,s)) &
                        call error(p,'CHARACTER POINTER requires private default CHARACTER(1) owning storage')
                else
                    if(.not.potential_pointer_result)call error(p,'CHARACTER POINTER requires an owning module function')
                end if
                if(p%diag%code/=0)return
            end if
            if(allocatable_attribute.and.dtype==ty_complex)then
                if(.not.valid_local_complex_allocatable(p%prog%symbols(s)))then
                    call error(p,'COMPLEX ALLOCATABLE requires a private local rank-one/two/three array');return
                end if
            end if
            pointer_initializer=pointer_attribute.and.peek(p)=='=>'
            if(pointer_attribute.and.(peek(p)=='='.or.pointer_initializer))then
                if(p%scope<0)then
                    if(.not.pointer_initializer.or..not.has_double_colon.or.dummy_attribute.or..not.module_real_pointer_slot(p%prog,s))then
                        call error(p,'module POINTER initialization requires an owning REAL array and NULL()');return
                    end if
                else
                if(.not.pointer_initializer.or.p%scope/=0.or.p%lexical_block/=0.or.dtype/=ty_integer.or.rkind/=4.or. &
                   kind_expr/=0.or..not.has_double_colon.or..not.declarator_shape.or.dim_start/=0.or. &
                   save_attribute.or.dummy_attribute.or.optional_attribute.or.allocatable_attribute.or.target_attribute.or. &
                   parameter_attribute.or.public_attribute.or.private_attribute.or.is_class)then
                    call error(p,'POINTER declaration initialization is unsupported');return
                end if
                associate(v=>p%prog%symbols(s))
                if(v%rank/=1.or.v%lower_expr/=0.or.v%upper_expr/=0.or.v%lower_bound/=1.or.v%upper_bound/=0.or. &
                   v%is_automatic.or.v%assumed_shape.or.v%assumed_size)then
                    call error(p,'POINTER declaration initialization is unsupported');return
                end if
                end associate
                end if
            end if
            if(pointer_attribute.and.dtype==ty_complex)then
                if(.not.valid_local_complex_pointer(p%prog,s,p%scope))then
                    call error(p,'COMPLEX POINTER requires a private rank-one subroutine local');return
                end if
            end if
            if(allocatable_attribute.and.p%prog%symbols(s)%rank==0.and.dtype/=ty_character) then
                call error(p,'ALLOCATABLE requires deferred-shape rank-one/two/three array or scalar CHARACTER');return
            end if
            if(size_formal.and.p%prog%symbols(s)%rank/=0)then
                call error(p,'SIZE dummy requires a scalar default INTEGER');return
            end if
            if(name=='size'.and.p%prog%symbols(s)%rank/=0)then
                if(p%prog%symbols(s)%rank/=1.or.p%prog%symbols(s)%is_automatic.or. &
                   p%prog%symbols(s)%assumed_shape.or.p%prog%symbols(s)%assumed_size.or.peek(p)=='=')then
                    call error(p,'SIZE local array requires plain fixed rank-one storage');return
                end if
            end if
            if(peek(p)=='='.and..not.has_double_colon) then
                call error(p,'Declaration initialization requires ::');return
            end if
            has_initializer=take(p,'=')
            if(pointer_initializer)then
                call expect(p,'=>')
                if(peek(p)/='null')then
                    call error(p,'POINTER declaration initialization is unsupported');return
                end if
                null_expr=expr_t(kind=ex_call,op='null',line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                allocate(null_expr%args(0))
                call expect(p,'null');call expect(p,'(');call expect(p,')')
                if(p%diag%code/=0)return
                if(p%scope<0)then
                    p%prog%symbols(s)%module_pointer_initially_null=.true.
                else
                    e=add_expr(p,null_expr)
                    ! MAIN is entered once per execution; use a declaration-entry opcode.
                    ins=instruction_t(op=op_pointer_assign,symbol=s,a=e,line=line,column=col)
                    j=emit(p,ins)
                end if
            else if(has_initializer) then
                if(is_derived_type(dtype).and.valid_local_fixed_mixed_record_vector(p%prog,s,p%scope,require_membership=.false.))then
                    call error(p,'Private fixed or automatic mixed record vectors cannot have declaration initializers');return
                end if
                if(allocatable_attribute) then
                    call error(p,'ALLOCATABLE declaration initialization is unsupported');return
                end if
                if(dummy_attribute) then
                    call error(p,'Dummy argument initializers are unsupported'); return
                end if
                saved_initializer=p%scope>0.and..not.parameter_attribute
                if(saved_initializer) then
                    if(p%prog%procedures(p%scope)%is_pure) then
                        call error(p,'PURE/SIMPLE procedures cannot declare SAVE or initialized mutable locals');return
                    end if
                    if((p%prog%symbols(s)%rank/=0.and..not.(p%prog%symbols(s)%rank<=2.and. &
                       (dtype==ty_integer.or.dtype==ty_real.or.dtype==ty_logical))).or. &
                       dtype<ty_integer.or.dtype>ty_complex.or. &
                       target_attribute.or.pointer_attribute.or.is_class.or. &
                       (dtype==ty_character.and.charlen<0)) then
                        call error(p,'SAVE supports initialized intrinsic scalar procedure locals only');return
                    end if
                end if
                start_expr=p%prog%ne+1
                ! Only this declaration lane may parse a nested structure
                ! constructor. The shared initializer proof subsequently
                ! requires each record argument to be a prior flat constant.
                if(parameter_attribute.and.is_derived_type(dtype))p%record_parameter_type=dtype
                p%forward_constructor_context=p%scope==0.and.p%lexical_block==0.and.parameter_attribute.and. &
                    (dtype==ty_integer.or.dtype==ty_real).and.p%prog%symbols(s)%rank==1.and..not.implied_parameter
                e=expression(p,0)
                p%forward_constructor_context=.false.
                p%record_parameter_type=0
                if(p%diag%code/=0) return
                if(implied_parameter)then
                    inferred_extent=implied_parameter_constructor_extent(p%prog,e,dtype,rkind)
                    if(inferred_extent<0)then
                        call error(p,'Implied-shape PARAMETER requires a matching flat scalar constant array constructor');return
                    end if
                    inferred_upper=inferred_lower+int(inferred_extent,int64)-1_int64
                    if(inferred_upper< -2147483648_int64.or.inferred_upper>2147483647_int64)then
                        call error(p,'Implied-shape array bound exceeds supported INTEGER range');return
                    end if
                    p%prog%symbols(s)%upper_bound=inferred_upper
                    call check_declared_array_budget(p)
                    if(p%diag%code/=0)return
                end if
                if(.not.(parameter_attribute.and.is_derived_type(dtype)))then
                    call require_constant(p,e,'Declaration initializers must be constant expressions')
                    if(p%diag%code/=0) return
                end if
                call assignment_types(p,dtype,p%prog%expressions(e)%typ)
                if(p%diag%code/=0) return
                if(p%prog%expressions(e)%rank>0) then
                    if(p%prog%expressions(e)%rank/=p%prog%symbols(s)%rank) then
                        call error(p,'Array initializer ranks do not conform');return
                    end if
                    if(p%prog%expressions(e)%extent>=0.and. &
                       p%prog%expressions(e)%extent/=shape_size(symbol_dims(p%prog%symbols(s)))) then
                        call error(p,'Array initializer shapes do not conform');return
                    end if
                    if(p%prog%expressions(e)%rank>=2) then
                        initializer_dims=p%prog%expressions(e)%dims
                        if(any(initializer_dims<0)) then
                            call evaluate_constant_shape(p%prog,e,initializer_dims,p%diag)
                            if(p%diag%code/=0) then
                                p%diag%code=1
                                p%diag%message='Invalid declaration initializer shape: '//p%diag%message
                                return
                            end if
                        end if
                        if(any(initializer_dims/=symbol_dims(p%prog%symbols(s)))) then
                            call error(p,'Array initializer shapes do not conform');return
                        end if
                    end if
                end if
                p%prog%symbols(s)%initializer_expr=e
                if(typ==ty_character.and.charlen<0.and.kind_expr==0.and.parameter_attribute) then
                    ! LEN=* on a named constant is inferred separately for each
                    ! entity, including scalar expansion to zero-sized arrays.
                    if(p%prog%expressions(e)%rank==0) then
                        call evaluate_constant(p%prog,e,constant,p%diag,dtype,rkind)
                        if(p%diag%code/=0) then
                            p%diag%code=1;p%diag%message='Invalid PARAMETER initializer: '//p%diag%message;return
                        end if
                        entity_charlen=len(constant%s)
                    else
                        ! Array expression lengths are uniform and known even
                        ! when the expression contains no elements.
                        entity_charlen=p%prog%expressions(e)%character_len
                    end if
                    if(entity_charlen<0.or.entity_charlen>65536) then
                        call error(p,'Inferred CHARACTER length outside supported range (0:65536)');return
                    end if
                    p%prog%symbols(s)%character_len=entity_charlen
                end if
                if(parameter_attribute.and.is_derived_type(dtype))then
                    if(.not.valid_record_parameter_initializer(p%prog,s))then
                        call error(p,'Derived PARAMETER requires a bounded constant positional constructor or earlier named constant');return
                    end if
                    call cache_record_parameter(p%prog,s,constant,p%diag)
                    if(p%diag%code/=0)then
                        p%diag%code=1
                        p%diag%message='Invalid derived PARAMETER initializer: '//p%diag%message
                        return
                    end if
                    p%prog%symbols(s)%constant_value=constant
                    p%prog%symbols(s)%parameter_ready=.true.
                else if(parameter_attribute.or.p%scope<0.or.saved_initializer) then
                    if(p%prog%symbols(s)%rank>0) then
                        if(p%prog%expressions(e)%rank>0) then
                            call evaluate_constant_array(p%prog,e,constants,p%diag,dtype,rkind)
                        else
                            call evaluate_constant(p%prog,e,constant,p%diag,dtype,rkind)
                            allocate(constants(int(shape_size(symbol_dims(p%prog%symbols(s))))),source=constant)
                        end if
                        if(p%diag%code==0) then
                            if(size(constants,kind=int64)/=shape_size(symbol_dims(p%prog%symbols(s)))) then
                                call error(p,'Array PARAMETER initializer shapes do not conform');return
                            end if
                            if(typ==ty_character) then
                                do j=1,size(constants)
                                    constants(j)%s=constants(j)%s(:min(len(constants(j)%s),entity_charlen))// &
                                        repeat(' ',max(0,entity_charlen-len(constants(j)%s)))
                                end do
                            end if
                            p%prog%symbols(s)%constant_values=constants
                        end if
                        if(allocated(constants)) deallocate(constants)
                    else
                        call evaluate_constant(p%prog,e,constant,p%diag,dtype,rkind)
                        if(typ==ty_character.and.p%diag%code==0) &
                            constant%s=constant%s(:min(len(constant%s),entity_charlen))//repeat(' ',max(0,entity_charlen-len(constant%s)))
                    end if
                    if(p%diag%code/=0) then
                        p%diag%code=1; p%diag%message='Invalid PARAMETER initializer: '//p%diag%message; return
                    end if
                    p%prog%symbols(s)%constant_value=constant; p%prog%symbols(s)%parameter_ready=.true.
                    p%prog%symbols(s)%is_saved=saved_initializer
                    if(saved_initializer.and.p%prog%symbols(s)%rank>0)then
                        p%prog%symbols(s)%constant_value=value_t()
                        if(.not.valid_saved_fixed_vector(p%prog,s).and..not.valid_saved_fixed_matrix(p%prog,s))then
                            call error(p,'Initialized SAVE arrays require same-kind literal constructors (RESHAPE for rank two)');return
                        end if
                        call check_declared_array_budget(p)
                        if(p%diag%code/=0)return
                    end if
                else
                    ins=instruction_t(); ins%op=op_assign; ins%symbol=s; ins%a=e
                    ins%line=line; ins%column=col; j=emit(p,ins)
                end if
            else if(save_attribute.and.p%scope>0) then
                if(p%scope<=0.or.dtype<ty_integer.or.dtype>ty_complex.or.p%lexical_block/=0) then
                    call error(p,'SAVE requires a constant initializer in this subset');return
                end if
                if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple) then
                    call error(p,'PURE/SIMPLE procedures cannot declare SAVE or initialized mutable locals');return
                end if
                ! A static slot does not make the initial value defined.
                p%prog%symbols(s)%is_saved=.true.
                if(p%prog%symbols(s)%rank>0)call check_declared_array_budget(p)
                if(p%diag%code/=0)return
                if(.not.valid_saved_local(p%prog,s)) then
                    call error(p,'Invalid uninitialized SAVE local');return
                end if
            else if(parameter_attribute) then
                call error(p,'PARAMETER requires a constant initializer'); return
            end if
            if(save_attribute.and.p%scope<=0)then
                if(.not.valid_redundant_top_save(p%prog,s))then
                    call error(p,'Module or main SAVE requires supported intrinsic scalar or rank-one/two/three storage');return
                end if
            end if
            if(implied_parameter)then
                if(.not.valid_implied_shape_parameter(p%prog,s))then
                    call error(p,'Invalid implied-shape PARAMETER cache');return
                end if
                if(peek(p)==',')then
                    call error(p,'Implied-shape PARAMETER requires one declaration entity');return
                end if
            end if
            first_entity=.false.
            if(.not.take(p,',')) exit
        end do
        call finish_line(p)
    end subroutine
    logical function implied_parameter_spec(p) result(ok)
        type(parser_t),intent(in)::p
        integer::j
        ok=.false.;j=p%p
        if(p%tokens(j)%text/='*')then
            if(p%tokens(j)%text=='+'.or.p%tokens(j)%text=='-')j=j+1
            if(j+3>p%n)return
            if(p%tokens(j)%kind/=tk_integer.or.p%tokens(j+1)%text/=':')return
            j=j+2
        end if
        if(j+1>p%n)return
        ok=p%tokens(j)%kind==tk_op.and.p%tokens(j)%text=='*'.and. &
           p%tokens(j+1)%kind==tk_op.and.p%tokens(j+1)%text==')'
    end function
    subroutine dummy_shape(p,symbol)
        type(parser_t),intent(inout)::p
        integer,intent(in)::symbol
        type(value_t)::lo
        integer::first,dim,j,depth,lower_roots(3)
        integer(int64)::lower_values(3)
        logical::explicit_shape
        if(take(p,'*'))then
            call expect(p,')')
            if(p%diag%code/=0)return
            p%prog%symbols(symbol)%rank=1
            p%prog%symbols(symbol)%upper_bound=0_int64
            p%prog%symbols(symbol)%assumed_size=.true.
            if(.not.valid_assumed_size_numeric_dummy(p%prog,symbol,require_membership=.false.)) &
                call error(p,'Assumed-size (*) requires a plain required rank-one INTEGER or REAL dummy with INTENT')
            return
        end if
        ! An assumed-shape dimension ends in a top-level colon. Inspect tokens
        ! without consuming expressions, then use the existing explicit parser.
        explicit_shape=.true.;depth=0
        do j=p%p,p%n
            if(p%tokens(j)%text=='(') depth=depth+1
            if(p%tokens(j)%text==')') then
                if(depth==0) exit
                depth=depth-1
            end if
            if(depth/=0) cycle
            if(p%tokens(j)%text==':'.and.j<p%n) then
                if(p%tokens(j+1)%text==')'.or.p%tokens(j+1)%text==',') explicit_shape=.false.
            end if
            if(p%tokens(j)%text==',') exit
        end do
        if(explicit_shape) then
            call array_shape(p,symbol,allow_workspace_matrix=.true.)
            if(p%diag%code/=0)return
            if(p%prog%symbols(symbol)%is_optional.and..not.valid_optional_explicit_dummy(p%prog%symbols(symbol))) then
                call error(p,'OPTIONAL explicit-shape dummies require plain rank-one INTEGER or REAL INTENT(IN)')
            end if
            return
        end if
        do dim=1,3
            first=0; lo%i=1_int64
            if(peek(p)/=':') first=constant_bound(p,lo)
            call expect(p,':')
            if(peek(p)/=')'.and.peek(p)/=',') then
                call error(p,'Only rank-one/two/three assumed-shape dummy arrays are supported'); return
            end if
            if(p%diag%code/=0) return
            lower_roots(dim)=first
            lower_values(dim)=lo%i
            if(.not.take(p,',')) exit
            if(dim==3) then
                call error(p,'Only rank-one, rank-two and rank-three arrays are supported'); return
            end if
        end do
        call expect(p,')')
        if(p%diag%code/=0)return
        ! Constant evaluation of a later axis must not see a partly
        ! published descriptor, especially for a required TYPE dummy.
        associate(v=>p%prog%symbols(symbol))
        v%rank=dim
        v%assumed_shape=.true.
        v%lower_expr=lower_roots(1)
        v%lower_bound=lower_values(1);v%upper_bound=lower_values(1)-1_int64
        if(dim>=2)then
            v%lower_expr2=lower_roots(2)
            v%lower_bound2=lower_values(2);v%upper_bound2=lower_values(2)-1_int64
        end if
        if(dim>=3)then
            v%lower_expr3=lower_roots(3)
            v%lower_bound3=lower_values(3);v%upper_bound3=lower_values(3)-1_int64
        end if
        end associate
    end subroutine
    subroutine deferred_shape(p,symbol)
        type(parser_t),intent(inout)::p
        integer,intent(in)::symbol
        integer::d
        do d=1,3
            call expect(p,':')
            if(p%diag%code/=0) return
            p%prog%symbols(symbol)%rank=d
            if(.not.take(p,',')) exit
            if(d==3) then
                call error(p,'Only rank-one, rank-two and rank-three ALLOCATABLE arrays are supported');return
            end if
        end do
        call expect(p,')')
        p%prog%symbols(symbol)%lower_bound=1_int64;p%prog%symbols(symbol)%upper_bound=0_int64
        if(p%prog%symbols(symbol)%rank>=2) then
            p%prog%symbols(symbol)%lower_bound2=1_int64;p%prog%symbols(symbol)%upper_bound2=0_int64
        end if
        if(p%prog%symbols(symbol)%rank==3) then
            p%prog%symbols(symbol)%lower_bound3=1_int64;p%prog%symbols(symbol)%upper_bound3=0_int64
        end if
    end subroutine
    subroutine array_shape(p,symbol,allow_workspace_matrix)
        type(parser_t),intent(inout)::p
        integer,intent(in)::symbol
        logical,intent(in),optional::allow_workspace_matrix
        integer::first,last,dim
        logical::automatic,workspace_matrix,imported_axes(3)
        type(value_t)::lo,hi
        workspace_matrix=.false.;imported_axes=.false.
        if(present(allow_workspace_matrix))workspace_matrix=allow_workspace_matrix
        do dim=1,3
            if(dim==2.and.workspace_matrix.and.peek(p)=='*')then
                p%p=p%p+1
                call expect(p,')')
                if(p%diag%code/=0)return
                associate(v=>p%prog%symbols(symbol))
                v%rank=2;v%assumed_size=.true.;v%upper_bound2=0_int64
                end associate
                if(workspace_matrix_extent_slot(p%prog,symbol,require_membership=.false.)<0) &
                    call error(p,'Rank-two workspace dummy requires x(lead,*) with a positive default INTEGER literal or required INTEGER INTENT(IN) bound')
                return
            end if
            first=declaration_bound(p,symbol,hi,automatic,allow_imported=dim<=2)
            if(automatic.and.p%diag%code==0)then
                if(valid_compound_integer_generic_call(p%prog,first,require_bound=.false.)) &
                    imported_axes(dim)=imported_compound_bound_generic(p%prog,p%prog%expressions(first)%generic_id,p%scope)
            end if
            if(automatic) p%prog%symbols(symbol)%is_automatic=.true.
            if(p%diag%code/=0) return
            lo%tag=ty_integer; lo%i=1_int64; last=first; first=0
            if(take(p,':')) then
                first=last; lo=hi
                last=declaration_bound(p,symbol,hi,automatic,allow_imported=.false.)
                if(automatic) p%prog%symbols(symbol)%is_automatic=.true.
            end if
            if(p%diag%code/=0) return
            if(mixed_record_size_bound_owner(p%prog,first,p%scope,require_membership=.false.)/=0)then
                call error(p,'Mixed record SIZE requires a default lower bound and one REAL8 extent');return
            end if
            if(mixed_record_size_bound_owner(p%prog,last,p%scope,require_membership=.false.)/=0)then
                if(first/=0.or.dim/=1.or.peek(p)/=')')then
                    call error(p,'Mixed record SIZE requires a default lower bound and one REAL8 extent');return
                end if
            end if
            ! Check each bound before subtraction, including INTEGER(kind=8)
            ! constants that would otherwise overflow upper-lower+1 in int64.
            if(lo%i< -2147483648_int64.or.lo%i>2147483647_int64.or. &
               hi%i< -2147483648_int64.or.hi%i>2147483647_int64) then
                call error(p,'Array bound exceeds supported INTEGER range'); return
            end if
            p%prog%symbols(symbol)%rank=dim
            if(dim==1) then
                p%prog%symbols(symbol)%lower_bound=lo%i
                p%prog%symbols(symbol)%upper_bound=hi%i
                p%prog%symbols(symbol)%lower_expr=first
                p%prog%symbols(symbol)%upper_expr=last
            else if(dim==2) then
                p%prog%symbols(symbol)%lower_bound2=lo%i
                p%prog%symbols(symbol)%upper_bound2=hi%i
                p%prog%symbols(symbol)%lower_expr2=first
                p%prog%symbols(symbol)%upper_expr2=last
            else
                p%prog%symbols(symbol)%lower_bound3=lo%i
                p%prog%symbols(symbol)%upper_bound3=hi%i
                p%prog%symbols(symbol)%lower_expr3=first
                p%prog%symbols(symbol)%upper_expr3=last
            end if
            if(.not.take(p,',')) exit
            if(dim==3) then
                call error(p,'Only rank-one, rank-two and rank-three arrays are supported'); return
            end if
        end do
        call expect(p,')')
        if(p%diag%code/=0) return
        if(any(imported_axes))then
            associate(v=>p%prog%symbols(symbol))
            if(v%rank>2.or.(v%rank==2.and.(.not.all(imported_axes(:2)).or.v%typ/=ty_real)))then
                call error(p,'Imported compound matrix bounds require two complete default-lower REAL extents');return
            end if
            end associate
        end if
        call check_declared_array_budget(p)
    end subroutine
    subroutine check_declared_array_budget(p)
        type(parser_t),intent(inout)::p
        integer::j
        integer(int64)::total,n,extents(3)
        character(32)::limit_text
        total=0_int64
        do j=1,p%prog%ns
            if(p%prog%symbols(j)%rank==0.or.p%prog%symbols(j)%assumed_shape.or.p%prog%symbols(j)%is_automatic.or.p%prog%symbols(j)%is_allocatable.or.p%prog%symbols(j)%is_pointer) cycle
            extents=symbol_dims(p%prog%symbols(j))
            ! Bound subtraction is int64; reject huge extents before product.
            if(any(extents>2147483647_int64)) then
                call error(p,'Array dimension extent exceeds supported INTEGER range'); return
            end if
            n=shape_size(extents)
            ! An individually oversized ordinary procedure-local vector has
            ! no storage unless its frame is entered. The runtime still
            ! rejects activation without allocating the oversized vector.
            if(n>max_array_elements.and.frame_only_fixed_vector(p%prog%symbols(j)))cycle
            total=total+n
            if(total>max_array_elements) then
                write(limit_text,'(i0)') max_array_elements
                call error(p,'Total array element limit exceeded ('//trim(limit_text)//')'); return
            end if
        end do
    end subroutine
    pure function symbol_dims(symbol) result(dims)
        type(symbol_t),intent(in)::symbol
        integer(int64)::dims(3)
        dims=[max(0_int64,symbol%upper_bound-symbol%lower_bound+1_int64),1_int64,1_int64]
        if(symbol%rank>=2) dims(2)=max(0_int64,symbol%upper_bound2-symbol%lower_bound2+1_int64)
        if(symbol%rank==3) dims(3)=max(0_int64,symbol%upper_bound3-symbol%lower_bound3+1_int64)
    end function
    integer function declaration_bound(p,symbol,value,automatic,allow_imported) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::symbol
        type(value_t),intent(out)::value
        logical,intent(out)::automatic
        logical,intent(in)::allow_imported
        type(diagnostic_t)::constant_diag
        integer::saved_bound_declaration,forward_before,saved_compound_start
        logical::saved_pending,pending,saved_mixed,pending_mixed
        automatic=.false.;value=value_t(tag=ty_integer,i=0_int64)
        saved_bound_declaration=p%bound_declaration_symbol
        saved_pending=p%new_record_matrix_size_bound
        saved_mixed=p%new_mixed_record_size_bound
        p%bound_declaration_symbol=symbol
        p%new_record_matrix_size_bound=.false.
        p%new_mixed_record_size_bound=.false.
        forward_before=p%n_forward_compound_bounds
        saved_compound_start=p%compound_bound_start;p%compound_bound_start=p%p
        root=expression(p,0)
        p%compound_bound_start=saved_compound_start
        pending=p%new_record_matrix_size_bound
        pending_mixed=p%new_mixed_record_size_bound
        p%bound_declaration_symbol=saved_bound_declaration
        p%new_record_matrix_size_bound=saved_pending
        p%new_mixed_record_size_bound=saved_mixed
        if(p%diag%code/=0) return
        if(p%n_forward_compound_bounds/=forward_before)then
            if(p%n_forward_compound_bounds/=forward_before+1.or. &
               p%forward_compound_root(p%n_forward_compound_bounds)/=root.or.peek(p)/=')')then
                call error(p,'Deferred generic must be the complete rank-one local INTEGER upper bound');return
            end if
            p%forward_compound_owner(p%n_forward_compound_bounds)=symbol
            automatic=.true.
            return
        end if
        if(pending_mixed)then
            if(.not.valid_mixed_record_size_bound(p%prog,root,p%scope,symbol,require_membership=.false.,complete=.false.))then
                call error(p,'Mixed record specification expression requires exactly SIZE of the earlier required INOUT dummy');return
            end if
        end if
        if(pending)then
            if(.not.valid_readonly_record_matrix_size_bound(p%prog,root,p%scope,symbol,require_membership=.false.))then
                call error(p,'Record matrix specification expression requires exactly SIZE(prior input matrix, literal DIM)');return
            end if
        end if
        if(p%prog%expressions(root)%typ/=ty_integer.or.p%prog%expressions(root)%rank/=0) then
            call error(p,'Array bounds must be scalar INTEGER expressions');return
        end if
        call require_constant(p,root,'Array bounds must be constant expressions outside procedure locals')
        if(p%diag%code/=0) then
            constant_diag=p%diag;p%diag=diagnostic_t()
            if(p%scope<=0.or.p%prog%symbols(symbol)%is_parameter) then
                p%diag=constant_diag;return
            end if
            if(p%prog%symbols(symbol)%is_dummy) then
                if(.not.valid_dummy_bound(p%prog,root,p%scope).and. &
                   .not.(p%prog%symbols(symbol)%intentless_vector.and. &
                         (valid_intentless_leading_root(p%prog,root,p%scope,require_slot=.false.).or. &
                          valid_legacy_expand_shape_expr(p%prog,root,p%scope,.false.).or. &
                          valid_sum_vector_expr(p%prog,root,p%scope,.false.).or. &
                          valid_border_shift_expr(p%prog,root,p%scope,.false.).or. &
                          valid_border_shift_expr(p%prog,root,p%scope,.false.,amount=-2).or. &
                          valid_border_shift_expr(p%prog,root,p%scope,.false.,amount=1).or. &
                          valid_border_shift_expr(p%prog,root,p%scope,.false.,amount=-1)))) then
                    call error(p,'Unsupported explicit-shape dummy bound: require a supported INTEGER specification expression')
                    return
                end if
            else if(.not.valid_automatic_bound(p%prog,root,p%scope)) then
                if(valid_legacy_auto_local_bound(p%prog,symbol,root,.false.))then
                    if(peek(p)==')')then
                        automatic=.true.;return
                    end if
                    if(module_explicit_subroutine(p%prog,p%scope).and.peek(p)==',')then
                        automatic=.true.;return
                    end if
                    if(peek(p)==','.and.p%p+2<=p%n)then
                        if(p%tokens(p%p+1)%kind==tk_name.and.p%tokens(p%p+2)%text==')')then
                            automatic=.true.;return
                        end if
                    end if
                end if
                if(allow_imported.and.(peek(p)==')'.or.peek(p)==','))then
                    if(valid_compound_integer_generic_call(p%prog,root,require_bound=.false.))then
                        if(imported_compound_bound_generic(p%prog,p%prog%expressions(root)%generic_id,p%scope))then
                            associate(v=>p%prog%symbols(symbol))
                            if(.not.(v%is_allocatable.or.v%is_pointer.or.v%is_saved.or.v%is_target).and. &
                               ((v%typ==ty_integer.and.v%real_kind==4).or. &
                                (v%typ==ty_real.and.any(v%real_kind==[4,8]))))then
                                automatic=.true.;return
                            end if
                            end associate
                        end if
                    end if
                end if
                call error(p,'Unsupported automatic array bound: require a supported INTEGER specification expression')
                return
            end if
            automatic=.true.;return
        end if
        call evaluate_constant(p%prog,root,value,p%diag)
        if(p%diag%code/=0) then
            p%diag%code=1;p%diag%message='Invalid constant array bound: '//p%diag%message
        end if
    end function
    integer function constant_component_bound(p,bound) result(root)
        type(parser_t),intent(inout)::p
        integer(int64),intent(out)::bound
        type(value_t)::value
        bound=0_int64
        root=expression(p,0)
        if(p%diag%code/=0)return
        if(.not.valid_component_initializer(p%prog,root,p%scope,0))then
            call error(p,'Fixed component bounds require supported scalar INTEGER constant expressions');return
        end if
        if(p%prog%expressions(root)%typ/=ty_integer)then
            call error(p,'Fixed component bounds require supported scalar INTEGER constant expressions');return
        end if
        call evaluate_constant(p%prog,root,value,p%diag)
        if(p%diag%code/=0)then
            p%diag%code=1;p%diag%message='Invalid fixed component bound: '//p%diag%message;return
        end if
        bound=value%i
    end function
    integer function constant_bound(p,value) result(root)
        type(parser_t),intent(inout)::p
        type(value_t),intent(out)::value
        integer::first
        first=p%prog%ne+1
        root=expression(p,0)
        if(p%diag%code/=0) return
        if(p%prog%expressions(root)%typ/=ty_integer.or.p%prog%expressions(root)%rank/=0) then
            call error(p,'Array bounds must be INTEGER constant expressions'); return
        end if
        call require_constant(p,root,'Array bounds must be constant expressions; variable bounds are unsupported')
        if(p%diag%code/=0) return
        call evaluate_constant(p%prog,root,value,p%diag)
        if(p%diag%code/=0) then
            p%diag%code=1
            p%diag%message='Invalid constant array bound: '//p%diag%message
        end if
    end function
    recursive subroutine require_constant(p,root,message)
        type(parser_t),intent(inout)::p
        integer,intent(in)::root
        character(*),intent(in)::message
        integer::j,s
        if(p%diag%code/=0) return
        associate(e=>p%prog%expressions(root))
        select case(e%kind)
        case(ex_variable)
            s=e%symbol
            if(.not.p%prog%symbols(s)%is_parameter.or..not.p%prog%symbols(s)%parameter_ready) &
                call error(p,message)
        case(ex_element,ex_section,ex_substring)
            s=e%symbol
            if(.not.(e%kind==ex_substring.and.s==0)) then
                if(.not.p%prog%symbols(s)%is_parameter.or..not.p%prog%symbols(s)%parameter_ready) then
                    call error(p,message);return
                end if
            end if
            if(e%left/=0) call require_constant(p,e%left,message)
            if(e%right/=0) call require_constant(p,e%right,message)
            if(e%stride/=0) call require_constant(p,e%stride,message)
            if(e%left2/=0) call require_constant(p,e%left2,message)
            if(e%right2/=0) call require_constant(p,e%right2,message)
            if(e%stride2/=0) call require_constant(p,e%stride2,message)
            if(e%left3/=0) call require_constant(p,e%left3,message)
            if(e%right3/=0) call require_constant(p,e%right3,message)
            if(e%stride3/=0) call require_constant(p,e%stride3,message)
            if(e%third/=0) call require_constant(p,e%third,message)
        case(ex_component)
            if(.not.valid_record_parameter_component(p%prog,root)) call error(p,message)
        case(ex_user_call,ex_complex_part,ex_record,ex_gather_rows)
            call error(p,message)
        case(ex_unary,ex_binary)
            call require_constant(p,e%left,message)
            if(e%kind==ex_binary) call require_constant(p,e%right,message)
        case(ex_constructor_do)
            call require_constant(p,e%left,message)
            call require_constant(p,e%right,message)
            if(e%stride/=0) call require_constant(p,e%stride,message)
            do j=1,size(e%args)
                call require_constant(p,e%args(j),message)
            end do
        case(ex_constructor_index)
            if(.not.valid_constructor_index(p%prog,root)) call error(p,message)
        case(ex_boz_int)
            do j=1,size(e%args)
                call require_constant(p,e%args(j),message)
            end do
        case(ex_call,ex_constructor)
            ! KIND is a type inquiry, including for undefined data or unevaluated
            ! expressions. Its argument need not itself be a constant expression.
            if(e%kind==ex_call.and.(e%op=='minexponent'.or.e%op=='maxexponent'.or.is_decimal_model_inquiry(e%op))) then
                if(.not.bound_constant_expression(p%prog,root,0)) call error(p,message)
                return
            end if
            if(e%kind==ex_call.and.(e%op=='kind'.or.e%op=='new_line'.or.is_numeric_model_inquiry(e%op))) return
            if(e%kind==ex_call.and.is_bounds_inquiry(e%op))then
                if(bound_constant_expression(p%prog,root,0))return
            end if
            if(e%kind==ex_call.and.e%op=='size')then
                if(size(e%args)>=1.and.size(e%args)<=2)then
                    associate(source=>p%prog%expressions(e%args(1)))
                    if(source%kind==ex_variable)then
                        s=source%symbol
                        associate(v=>p%prog%symbols(s))
                        if(v%rank>=1.and.v%rank<=3.and..not.v%is_allocatable.and..not.v%is_pointer.and. &
                           .not.v%assumed_shape.and..not.v%is_automatic.and..not.v%is_dummy)then
                            if(size(e%args)==2)call require_constant(p,e%args(2),message)
                            return
                        end if
                        end associate
                    end if
                    end associate
                end if
            end if
            if(e%kind==ex_call.and.e%op=='shape') then
                if(size(e%args)>=1.and.size(e%args)<=2) then
                    associate(source=>p%prog%expressions(e%args(1)))
                    if(source%kind==ex_variable) then
                        s=source%symbol
                        if(.not.p%prog%symbols(s)%is_allocatable.and..not.p%prog%symbols(s)%assumed_shape.and. &
                           .not.p%prog%symbols(s)%is_automatic.and..not.p%prog%symbols(s)%is_dummy) then
                            if(size(e%args)==2) call require_constant(p,e%args(2),message)
                            return
                        end if
                    end if
                    end associate
                end if
            end if
            if(e%kind==ex_call.and.e%op=='storage_size')then
                if(size(e%args)==2)call require_constant(p,e%args(2),message)
                if(p%prog%expressions(e%args(1))%typ/=ty_character.or. &
                   p%prog%expressions(e%args(1))%character_len>=0)return
            end if
            if(e%kind==ex_call.and.e%op=='len') then
                if(p%prog%expressions(e%args(1))%character_len>=0) return
            end if
            do j=1,size(e%args)
                call require_constant(p,e%args(j),message)
            end do
        end select
        end associate
    end subroutine
    ! Scalars reduce rank; triplets preserve one dimension. Section descriptors
    ! are dynamic and evaluated once before assignment or argument association.
    recursive integer function character_array_substring_rhs(p,base) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::base
        type(expr_t)::e
        root=0
        e%kind=ex_character_array_substring;e%typ=ty_character;e%rank=1;e%extent=-1_int64
        e%third=base;e%symbol=p%prog%expressions(base)%symbol
        e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
        call expect(p,'(')
        if(peek(p)/=':')e%left=section_integer(p)
        if(p%diag%code/=0)return
        call expect(p,':')
        if(p%diag%code/=0)return
        if(peek(p)/=')')e%right=section_integer(p)
        if(p%diag%code/=0)return
        call expect(p,')')
        if(p%diag%code==0)root=add_expr(p,e)
        if(p%diag%code/=0)return
        if(.not.valid_character_array_substring(p%prog,root)) &
            call error(p,'Character array substring requires a whole private fixed-width rank-one source and bounded scalar INTEGER endpoints')
    end function

    recursive integer function element_substring(p,base) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::base
        type(expr_t)::e
        root=0
        if(p%prog%expressions(base)%kind/=ex_element.or.p%prog%expressions(base)%typ/=ty_character) then
            call error(p,'Substring suffix requires a scalar CHARACTER array element');return
        end if
        e%kind=ex_substring;e%typ=ty_character;e%symbol=p%prog%expressions(base)%symbol;e%third=base
        e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
        if(peek(p)/=':') e%left=section_integer(p)
        if(p%diag%code/=0) return
        call expect(p,':')
        if(p%diag%code/=0) return
        if(peek(p)/=')') e%right=section_integer(p)
        if(p%diag%code/=0) return
        call expect(p,')')
        if(p%diag%code==0) root=add_expr(p,e)
    end function
    recursive integer function array_subscript(p,symbol,second,third,allow_logical_scatter,main_matrix_actual) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::symbol
        integer,intent(out),optional::second,third
        logical,intent(in),optional::allow_logical_scatter,main_matrix_actual
        type(expr_t)::e
        integer::d,operands(3,3),first,rank
        logical::double_colon,is_triplet(3),vector_axis(3),logical_scatter
        root=0; operands=0; is_triplet=.false.;vector_axis=.false.
        if(present(second)) second=0
        if(present(third)) third=0
        rank=p%prog%symbols(symbol)%rank
        logical_scatter=.false.
        if(present(allow_logical_scatter)) then
            if(allow_logical_scatter)then
                associate(v=>p%prog%symbols(symbol))
                logical_scatter=(rank==1.or.rank==2).and.v%typ==ty_logical.and.v%scope==p%scope.and.p%scope>=0.and. &
                    v%lexical_block==p%lexical_block.and..not.(v%is_dummy.or.v%is_saved.or.v%is_allocatable.or. &
                    v%is_pointer.or.v%is_target.or.v%is_parameter)
                end associate
            end if
        end if
        if(rank==0.and.p%prog%symbols(symbol)%typ==ty_character) then
            e%kind=ex_substring;e%typ=ty_character;e%symbol=symbol
            e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
            if(peek(p)/=':') e%left=section_integer(p)
            if(p%diag%code/=0) return
            call expect(p,':')
            if(p%diag%code/=0) return
            if(peek(p)/=')') e%right=section_integer(p)
            if(p%diag%code/=0) return
            call expect(p,')')
            if(p%diag%code/=0) return
            root=add_expr(p,e);return
        end if
        if(rank<1.or.rank>3) then
            call error(p,'Cannot subscript a scalar variable'); return
        end if
        e%line=p%tokens(p%p)%line; e%column=p%tokens(p%p)%column
        do d=1,rank
            first=0
            if(peek(p)/=':'.and.peek(p)/='::') then
                first=expression(p,0)
                if(p%diag%code/=0) return
                if(p%prog%expressions(first)%typ/=ty_integer) then
                    call error(p,'Array subscript and triplet operands must be scalar INTEGER');return
                end if
                if(p%prog%expressions(first)%rank/=0) then
                    if(p%prog%expressions(first)%rank/=1)then
                        call error(p,'Vector subscripts require rank-one INTEGER expressions');return
                    end if
                    vector_axis(d)=.true.
                end if
            end if
            if(p%diag%code/=0) return
            operands(1,d)=first
            double_colon=take(p,'::')
            if(double_colon.or.peek(p)==':') then
                if(vector_axis(d))then
                    call error(p,'Array triplet bounds and stride must be scalar INTEGER');return
                end if
                is_triplet(d)=.true.
                if(.not.double_colon) call expect(p,':')
                if(double_colon) then
                    operands(3,d)=section_integer(p)
                else
                    if(peek(p)/=')'.and.peek(p)/=':'.and.peek(p)/=',') operands(2,d)=section_integer(p)
                    if(take(p,':')) operands(3,d)=section_integer(p)
                end if
            end if
            if(p%diag%code/=0) return
            if(d<rank) call expect(p,',')
            if(p%diag%code/=0) return
        end do
        if(peek(p)==',') then
            call error(p,'Array subscript count must match its rank'); return
        end if
        call expect(p,')')
        if(p%diag%code/=0) return
        if(any(vector_axis))then
            associate(v=>p%prog%symbols(symbol))
            if(v%is_pointer.or.v%typ<ty_integer.or.v%typ>ty_complex)then
                if(.not.((p%record_gather_rhs.or.p%record_gather_operator_rhs.or.p%record_gather_call_parse.or. &
                          p%nested_output_parse).and. &
                         p%lexical_block==0.and.rank==1.and. &
                         is_derived_type(v%typ)))then
                    call error(p,'Vector subscripts require an intrinsic non-POINTER array');return
                end if
            end if
            if(v%typ==ty_logical.and.present(allow_logical_scatter))then
                if(.not.logical_scatter)then
                    call error(p,'Vector row gathering is read-only; scatter assignment is unsupported');return
                end if
            end if
            e%typ=v%typ;e%real_kind=v%real_kind
            if(e%typ==ty_character)e%character_len=v%character_len
            end associate
            e%kind=ex_gather_rows;e%symbol=symbol
            e%left=operands(1,1);e%right=operands(2,1);e%stride=operands(3,1)
            e%left2=operands(1,2);e%right2=operands(2,2);e%stride2=operands(3,2)
            e%left3=operands(1,3);e%right3=operands(2,3);e%stride3=operands(3,3)
            e%rank=count(vector_axis.or.is_triplet)
            e%extent=-1_int64;e%dims=-1_int64;e%triplet=is_triplet
            root=add_expr(p,e)
            if(p%diag%code/=0)return
            if(is_derived_type(e%typ))then
                if(p%record_gather_call_parse.and..not.p%record_gather_rhs.and..not.p%record_gather_operator_rhs)then
                    if(.not.valid_flat_record_gather(p%prog,root).and..not.valid_out_record_gather(p%prog,root))then
                        call error(p,'Vector subscripts require an intrinsic non-POINTER array');return
                    end if
                end if
                if(.not.valid_flat_record_gather(p%prog,root).and. &
                   .not.valid_readonly_record_gather(p%prog,root,nested=.true.).and. &
                   .not.((p%record_gather_rhs.or.p%record_gather_call_parse).and.valid_out_record_gather(p%prog,root)).and. &
                   .not.(p%record_gather_operator_rhs.and.valid_auto_record_prefix_gather(p%prog,root)).and. &
                   .not.(p%nested_output_parse.and.valid_formatted_record_gather(p%prog,root))) &
                    call error(p,'Record gather requires a flat readonly owner and one private INTEGER selector vector')
            end if
            return
        end if
        if(any(is_triplet)) then
            e%kind=ex_section; e%typ=p%prog%symbols(symbol)%typ
            e%real_kind=p%prog%symbols(symbol)%real_kind; e%symbol=symbol
            e%left=operands(1,1); e%right=operands(2,1); e%stride=operands(3,1)
            e%left2=operands(1,2); e%right2=operands(2,2); e%stride2=operands(3,2)
            e%left3=operands(1,3); e%right3=operands(2,3); e%stride3=operands(3,3)
            e%triplet=is_triplet; e%rank=count(is_triplet); e%extent=-1_int64
            if(e%rank>=2) e%dims=-1_int64
            root=add_expr(p,e,main_matrix_actual=main_matrix_actual)
        else
            root=operands(1,1)
            if(present(second)) second=operands(1,2)
            if(present(third)) third=operands(1,3)
        end if
    end function
    recursive integer function section_integer(p) result(root)
        type(parser_t),intent(inout)::p
        root=expression(p,0)
        if(p%diag%code/=0) return
        if(p%prog%expressions(root)%typ/=ty_integer.or.p%prog%expressions(root)%rank/=0) &
            call error(p,'Array subscript and triplet operands must be scalar INTEGER')
    end function

    subroutine numeric_statement_label(p,value)
        type(parser_t),intent(inout)::p
        integer,intent(out)::value
        integer::j,ios
        character(:),allocatable::text
        value=0;text=peek(p)
        if(p%tokens(p%p)%kind/=tk_integer.or.len(text)<1.or.len(text)>5)then
            call error(p,'Statement label must be one to five decimal digits in 1..99999');return
        end if
        do j=1,len(text)
            if(.not.digit(text(j:j)))then
                call error(p,'Statement label must be one to five decimal digits in 1..99999');return
            end if
        end do
        read(text,*,iostat=ios)value
        if(ios/=0.or.value<1.or.value>99999) &
            call error(p,'Statement label must be one to five decimal digits in 1..99999')
    end subroutine
    subroutine labeled_format_statement(p,label_value)
        type(parser_t),intent(inout)::p
        integer,intent(in)::label_value
        integer::j,n,depth,line,col
        character(max_labeled_format_bytes)::text
        character(:),allocatable::part
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        do j=1,p%format_count
            if(p%labeled_formats(j)%scope/=p%scope.or.p%labeled_formats(j)%label/=label_value)cycle
            call error(p,'Duplicate FORMAT statement label in program unit');return
        end do
        if(p%format_count==max_format_labels)then
            call error(p,'FORMAT statement limit exceeded (128)');return
        end if
        p%p=p%p+1;n=0;depth=0
        do
            select case(p%tokens(p%p)%kind)
            case(tk_eof,tk_eol)
                call error(p,'Unclosed numeric FORMAT definition');return
            case(tk_string)
                part=p%tokens(p%p)%raw
            case default
                part=lower(peek(p))
                if(part=='(')depth=depth+1
                if(part==')')depth=depth-1
            end select
            if(len(part)>len(text)-n)then
                call error(p,'Numeric FORMAT definition exceeds 2048 bytes');return
            end if
            text(n+1:n+len(part))=part;n=n+len(part)
            p%p=p%p+1
            if(depth==0)exit
        end do
        call finish_line(p)
        if(p%diag%code/=0)return
        ! Validate even an unused FORMAT with the existing edit grammar;
        ! the independent per-WRITE type/extent check runs after resolution.
        call validate_print_format(text(:n),[integer::],p%diag,line,col,allow_reversion=.true.,allow_empty=.true.)
        if(p%diag%code/=0)return
        j=p%format_count+1;p%format_count=j
        p%labeled_formats(j)=format_label_t(label_value,p%scope,line,col,text(:n))
    end subroutine
    subroutine resolve_labeled_formats(p)
        type(parser_t),intent(inout)::p
        integer::i,j,k,pc,which
        type(instruction_t)::ins
        if(p%format_count==0.and.p%format_ref_count==0)return
        ! FORMAT shares the source label namespace but never supplies an
        ! instruction address to GO TO / ERR / END.
        do pc=1,p%prog%nc
            if(p%prog%code(pc)%statement_label==0)cycle
            do j=1,p%format_count
                if(p%labeled_formats(j)%scope/=p%prog%code(pc)%scope)cycle
                if(p%labeled_formats(j)%label/=p%prog%code(pc)%statement_label)cycle
                call fail(p%diag,'FORMAT label duplicates executable statement label in program unit', &
                    p%labeled_formats(j)%line,p%labeled_formats(j)%column);return
            end do
        end do
        do i=1,p%format_ref_count
            pc=p%format_pcs(i);ins=p%prog%code(pc);which=0;k=p%format_refs(i)
            do j=1,p%format_count
                if(p%labeled_formats(j)%scope/=ins%scope.or.p%labeled_formats(j)%label/=k)cycle
                which=j;exit
            end do
            if(which==0)then
                call fail(p%diag,'Numeric FORMAT label does not identify a FORMAT in this program unit',ins%line,ins%column);return
            end if
            ins%format=p%labeled_formats(which)%body
            call validate_output_format(p,ins)
            if(p%diag%code/=0)return
            p%prog%code(pc)%format=ins%format
        end do
    end subroutine
    subroutine resolve_open_error_labels(p)
        type(parser_t),intent(inout)::p
        integer,parameter::limit=128
        integer::labels(limit),errors(limit),ends(limit),nl,ne,nd,i,j,c,e,target,value,ng,failed
        logical::used(limit)
        nl=0;ne=0;nd=0;ng=0;used=.false.
        do c=1,p%prog%nc
            if(p%prog%code(c)%statement_label/=0)then
                if(nl==limit)then
                    call fail(p%diag,'Statement label limit exceeded (128)', &
                        p%prog%code(c)%line,p%prog%code(c)%column);return
                end if
                do j=1,nl
                    i=labels(j)
                    if(p%prog%code(i)%scope/=p%prog%code(c)%scope)cycle
                    if(p%prog%code(i)%statement_label==p%prog%code(c)%statement_label)then
                        call fail(p%diag,'Duplicate statement label in procedure', &
                            p%prog%code(c)%line,p%prog%code(c)%column);return
                    end if
                end do
                nl=nl+1;labels(nl)=c
            end if
            if(p%prog%code(c)%err_expr/=0)then
                if(ne==limit)then
                    call fail(p%diag,'OPEN ERR occurrence limit exceeded (128)', &
                        p%prog%code(c)%line,p%prog%code(c)%column);return
                end if
                ne=ne+1;errors(ne)=c
            end if
            if(p%prog%code(c)%end_expr/=0)then
                if(nd==limit)then
                    call fail(p%diag,'READ END occurrence limit exceeded (128)', &
                        p%prog%code(c)%line,p%prog%code(c)%column);return
                end if
                nd=nd+1;ends(nd)=c
            end if
        end do
        do i=1,ne
            c=errors(i);e=p%prog%code(c)%err_expr
            if(e<1.or.e>p%prog%ne)then
                call error(p,'Invalid OPEN ERR expression');return
            end if
            if(p%prog%expressions(e)%kind/=ex_literal.or.p%prog%expressions(e)%typ/=ty_integer)then
                call error(p,'OPEN ERR requires a numeric statement label');return
            end if
            value=int(p%prog%expressions(e)%value%i);target=0
            do j=1,nl
                e=labels(j)
                if(p%prog%code(e)%scope/=p%prog%code(c)%scope)cycle
                if(p%prog%code(e)%statement_label/=value)cycle
                target=e;used(j)=.true.;exit
            end do
            if(target==0)then
                call fail(p%diag,'OPEN ERR target label is missing from this procedure', &
                    p%prog%code(c)%line,p%prog%code(c)%column);return
            end if
            if(target<=c)then
                call fail(p%diag,'OPEN ERR requires a forward target in the same procedure', &
                    p%prog%code(c)%line,p%prog%code(c)%column);return
            end if
            select case(p%prog%code(target)%op)
            case(op_return,op_stop,op_error_stop,op_continue)
            case(op_print)
                if(p%prog%code(target)%a/=0)then
                    call fail(p%diag,'OPEN error-handler label requires static standard output', &
                        p%prog%code(target)%line,p%prog%code(target)%column);return
                end if
            case default
                call fail(p%diag,'I/O handler label requires standard output, RETURN, STOP or CONTINUE', &
                    p%prog%code(target)%line,p%prog%code(target)%column);return
            end select
            p%prog%code(c)%err_target=target
        end do
        do i=1,nd
            c=ends(i);e=p%prog%code(c)%end_expr
            if(e<1.or.e>p%prog%ne)then
                call error(p,'Invalid READ END expression');return
            end if
            if(p%prog%expressions(e)%kind/=ex_literal.or.p%prog%expressions(e)%typ/=ty_integer)then
                call error(p,'READ END requires a numeric statement label');return
            end if
            value=int(p%prog%expressions(e)%value%i);target=0
            do j=1,nl
                e=labels(j)
                if(p%prog%code(e)%scope/=p%prog%code(c)%scope)cycle
                if(p%prog%code(e)%statement_label/=value)cycle
                target=e;used(j)=.true.;exit
            end do
            if(target<=c)then
                call fail(p%diag,'READ END requires a forward target in the same procedure', &
                    p%prog%code(c)%line,p%prog%code(c)%column);return
            end if
            select case(p%prog%code(target)%op)
            case(op_continue,op_print,op_return,op_stop,op_error_stop)
            case default
                call fail(p%diag,'I/O handler label requires standard output, RETURN, STOP or CONTINUE', &
                    p%prog%code(target)%line,p%prog%code(target)%column);return
            end select
            if(p%prog%code(target)%op/=op_continue)then
                if(p%prog%code(c)%a/=0.or.p%prog%code(target)%op/=op_print)then
                    call fail(p%diag,'READ END target must be top-level CONTINUE or list-directed stdout for MAIN stdin', &
                        p%prog%code(c)%line,p%prog%code(c)%column);return
                end if
            end if
            p%prog%code(c)%end_target=target
        end do
        do c=1,p%prog%nc
            if(p%prog%code(c)%op/=op_goto)cycle
            ng=ng+1
            if(ng>limit)then
                call fail(p%diag,'GO TO occurrence limit exceeded (128)', &
                    p%prog%code(c)%line,p%prog%code(c)%column);return
            end if
            value=p%prog%code(c)%a;target=0
            do j=1,nl
                e=labels(j)
                if(p%prog%code(e)%scope/=p%prog%code(c)%scope)cycle
                if(p%prog%code(e)%statement_label/=value)cycle
                if(used(j).and..not.p%prog%code(e)%goto_label)then
                    call fail(p%diag,'GO TO and I/O labels cannot share a target', &
                        p%prog%code(c)%line,p%prog%code(c)%column);return
                end if
                target=e;used(j)=.true.;p%prog%code(e)%goto_label=.true.;exit
            end do
            if(target==0)then
                call fail(p%diag,'GO TO target label is missing from this procedure', &
                    p%prog%code(c)%line,p%prog%code(c)%column);return
            end if
            p%prog%code(c)%target=target
        end do
        if(.not.valid_goto_metadata(p%prog,failure_pc=failed))then
            if(failed>=1.and.failed<=p%prog%nc)then
                call fail(p%diag,'GO TO requires bounded same-procedure labels and matching active DO and IF ancestry', &
                          p%prog%code(failed)%line,p%prog%code(failed)%column)
            else
                call error(p,'GO TO requires bounded same-procedure labels and matching active DO and IF ancestry')
            end if
            return
        end if
        do j=1,nl
            if(used(j))cycle
            c=labels(j)
            call fail(p%diag,'Statement label must be referenced by OPEN ERR or READ END in the same procedure', &
                p%prog%code(c)%line,p%prog%code(c)%column);return
        end do
        if(.not.valid_read_end_metadata(p%prog))then
            call error(p,'READ END requires a verified forward top-level target and may exit only bare DO loops');return
        end if
        if(.not.valid_open_error_metadata(p%prog)) &
            call error(p,'OPEN ERR requires bounded forward labels in a flat procedure body')
    end subroutine

    logical function main_labeled_end(p,k) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::k
        ok=.false.
        if(k<1.or.k>p%n-2)return
        if(p%tokens(k)%kind/=tk_integer.or.p%tokens(k+1)%text/='end')return
        if(p%tokens(k)%line/=p%tokens(k+1)%line)return
        ok=p%tokens(k+2)%text=='program'.or.p%tokens(k+2)%kind==tk_eol
    end function

    recursive subroutine statements(p)
        type(parser_t),intent(inout)::p
        character(:),allocatable::s
        do while(p%diag%code==0)
            s=peek(p)
            if(s=='<eof>')return
            if(p%scope==0.and.p%block_depth==0.and.p%lexical_block==0)then
                if(main_labeled_end(p,p%p))return
            end if
            if(s=='case'.and.p%select_depth>0)then
                ! CASE is a contextual keyword. A scalar or array assignment
                ! to an object called CASE must not end the current arm.
                if(.not.read_is_assignment(p).and.p%tokens(p%p+1)%text/=':')return
            end if
            if(s=='end'.or.s=='else'.or.s=='elseif'.or.s=='endif'.or.s=='enddo'.or. &
               s=='endblock'.or.s=='endassociate'.or.s=='contains'.or.s=='<eof>')then
                if(p%tokens(p%p+1)%text/=':')return
            end if
            call statement(p)
        end do
    end subroutine
    recursive subroutine statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::j,label_value,before,token_line,label_end,label_depth
        character(63)::construct_name
        logical::labeled_call
        ! Nested labels require a bounded handler and verified branch ancestry.
        ! Preserve source coordinates at the statement rather than its label.
        if(p%tokens(p%p)%kind==tk_integer)then
            if(p%lexical_block/=0)then
                call error(p,'Statement labels cannot be nested in BLOCK or ASSOCIATE');return
            end if
            label_depth=p%block_depth
            call numeric_statement_label(p,label_value)
            if(p%diag%code/=0)return
            token_line=p%tokens(p%p)%line
            label_end=p%tokens(p%p)%column+len(p%tokens(p%p)%text)
            p%p=p%p+1
            if(p%tokens(p%p)%line/=token_line)then
                call error(p,'Statement label and handler must share one physical line');return
            end if
            if(p%tokens(p%p)%column<=label_end)then
                call error(p,'Statement label requires whitespace before its handler');return
            end if
            if(p%tokens(p%p)%kind/=tk_name)then
                call error(p,'Statement label requires an executable statement or FORMAT');return
            end if
            if(peek(p)=='format'.and.p%tokens(p%p+1)%text=='(')then
                call labeled_format_statement(p,label_value);return
            end if
            labeled_call=peek(p)=='call'.and.p%tokens(p%p+1)%text/=':'
            before=p%prog%nc
            call statement(p)
            if(p%diag%code/=0)return
            if(labeled_call)then
                ! A label may not jump into a lowering with separate
                ! preparation or control-flow instructions.
                if(p%prog%nc/=before+1)then
                    call error(p,'Labeled CALL must lower to one ordinary CALL instruction');return
                end if
                if(p%prog%code(before+1)%op/=op_call.and.p%prog%code(before+1)%op/=op_random_number)then
                    call error(p,'Labeled CALL requires a direct ordinary subroutine call');return
                end if
            end if
            if(p%prog%nc<=before)then
                call error(p,'Statement label requires an executable instruction');return
            end if
            associate(handler=>p%prog%code(before+1))
            select case(handler%op)
            case(op_assign,op_branch,op_do,op_print,op_return,op_stop,op_error_stop,op_continue)
            case(op_call)
                if(label_depth/=0.or..not.valid_goto_labeled_call(p%prog,handler))then
                    call error(p,'Labeled CALL requires a top-level direct ordinary subroutine call');return
                end if
            case(op_random_number)
                if(label_depth==0.or..not.valid_labeled_random_number(p%prog,handler))then
                    call error(p,'Labeled RANDOM_NUMBER requires a plain private scalar REAL in an ordinary module IF arm');return
                end if
            case default
                call error(p,'Unsupported labeled statement');return
            end select
            if(label_depth/=0.and.handler%op/=op_assign.and.handler%op/=op_random_number)then
                if((handler%op/=op_continue.or.p%active_do_entry(label_depth)==0).and. &
                   .not.valid_labeled_if_return(p%prog,before+1).and. &
                   .not.valid_labeled_block_if(p%prog,before+1))then
                    call error(p,'Nested statement labels require a local scalar assignment or direct DO CONTINUE');return
                end if
            end if
            handler%statement_label=label_value
            end associate
            return
        end if
        if(p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text==':') then
            call read_construct_name(p,construct_name);call expect(p,':')
            if(peek(p)=='block')then
                call block_statement(p,construct_name);return
            end if
            if(peek(p)/='do') then
                call error(p,'Only named DO and BLOCK constructs are supported');return
            end if
            call do_statement(p,construct_name);return
        end if
        select case(peek(p))
        case('data')
            if(p%tokens(p%p+1)%kind/=tk_name)then
                call assignment(p);return
            end if
            if(p%scope/=0.or.p%block_depth/=0.or.p%lexical_block/=0)then
                call error(p,'DATA is restricted to an unconditional MAIN statement');return
            end if
            do j=p%prog%entry_pc,p%prog%nc
                if(p%prog%code(j)%op/=op_main_char_data)cycle
                if(p%prog%code(j)%line/=p%tokens(p%p)%line.or.p%prog%code(j)%column/=p%tokens(p%p)%column)cycle
                do while(p%p<p%n.and.p%tokens(p%p)%kind/=tk_eol)
                    p%p=p%p+1
                end do
                call finish_line(p);return
            end do
            call error(p,'Unsupported DATA initializer source occurrence');return
        case('block'); call block_statement(p)
        case('associate')
            if(read_is_assignment(p))then
                call assignment(p)
            else
                call associate_statement(p)
            end if
        case('nullify'); call nullify_statement(p)
        case('allocate','deallocate'); call allocation_statement(p)
        case('exit','cycle'); call loop_transfer_statement(p)
        case('if'); call if_statement(p)
        case('go','goto')
            if(read_is_assignment(p))then
                call assignment(p)
            else
                if(p%lexical_block/=0.or.p%select_depth/=0)then
                    call error(p,'GO TO is not supported inside BLOCK, ASSOCIATE or SELECT CASE');return
                end if
                ins%op=op_goto;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
                if(take(p,'go'))then
                    call expect(p,'to')
                else
                    call expect(p,'goto')
                end if
                if(p%diag%code/=0)return
                call numeric_statement_label(p,ins%a)
                if(p%diag%code/=0)return
                p%p=p%p+1
                call finish_line(p)
                if(p%diag%code/=0)return
                j=emit(p,ins)
            end if
        case('do'); call do_statement(p)
        case('forall'); call forall_statement(p)
        case('where'); call where_statement(p)
        case('select'); call select_statement(p)
        case('print')
            if(p%scope>0) then
                if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple) then
                    call error(p,'Standard output is forbidden in PURE or SIMPLE procedures'); return
                end if
            end if
            call print_statement(p)
        case('call'); call call_statement(p)
        case('write'); call internal_write_statement(p)
        case('read')
            if(read_is_assignment(p)) then
                call assignment(p)
            else
                call read_statement(p)
            end if
        case('open','close')
            if(read_is_assignment(p))then
                call assignment(p)
            else
                call connection_statement(p)
            end if
        case('inquire')
            if(read_is_assignment(p)) then
                call assignment(p)
            else
                call inquire_name_statement(p)
            end if
        case('backspace')
            if(read_is_assignment(p)) then
                call assignment(p)
            else
                call backspace_statement(p)
            end if
        case('rewind')
            if(read_is_assignment(p)) then
                call assignment(p)
            else
                call rewind_statement(p)
            end if
        case('continue')
            if(read_is_assignment(p))then
                call assignment(p)
            else
                ins%op=op_continue;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
                p%p=p%p+1;call finish_line(p)
                if(p%diag%code/=0)return
                j=emit(p,ins)
            end if
        case('stop')
            ins%op=op_stop; ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
            if(p%scope>0) then
                if(p%prog%procedures(p%scope)%is_pure) call error(p,'STOP is not permitted in PURE procedures')
            end if
            p%p=p%p+1
            if(p%tokens(p%p)%kind/=tk_eol) ins%a=expression(p,0)
            if(p%diag%code/=0) return
            if(ins%a/=0) then
                if(p%prog%expressions(ins%a)%rank/=0.or. &
                   (p%prog%expressions(ins%a)%typ/=ty_integer.and.p%prog%expressions(ins%a)%typ/=ty_character)) &
                    call error(p,'STOP requires scalar INTEGER or CHARACTER code')
            end if
            call finish_line(p); j=emit(p,ins)
        case('return')
            if(p%scope<=0) then
                call error(p,'RETURN requires a procedure'); return
            end if
            ins%op=op_return; ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
            p%p=p%p+1; call finish_line(p); j=emit(p,ins)
        case('error')
            ! An immediate '=' is the only new statement form. A real
            ! ERROR STOP (standalone or after a logical IF) stays on its
            ! original validation and execution path.
            if(p%tokens(p%p+1)%kind==tk_op.and.p%tokens(p%p+1)%text=='=')then
                j=find_symbol(p,'error')
                if(p%diag%code/=0)return
                if(j<1)then
                    call error(p,'ERROR assignment needs an explicitly declared local REAL scalar');return
                end if
                associate(v=>p%prog%symbols(j))
                if(v%scope/=p%scope.or.p%scope<0.or.v%lexical_block/=0.or.v%typ/=ty_real.or.v%rank/=0)then
                    call error(p,'ERROR assignment needs an explicitly declared local REAL scalar');return
                end if
                end associate
                call assignment(p);return
            end if
            ins%op=op_error_stop; ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
            p%p=p%p+1; call expect(p,'stop')
            if(p%diag%code/=0) return
            if(p%tokens(p%p)%kind/=tk_eol) then
                ins%a=expression(p,0)
                if(p%diag%code/=0) return
                if(p%prog%expressions(ins%a)%rank/=0.or. &
                    (p%prog%expressions(ins%a)%typ/=ty_character.and.p%prog%expressions(ins%a)%typ/=ty_integer)) &
                    call error(p,'ERROR STOP requires a scalar character or integer code')
            end if
            call finish_line(p); j=emit(p,ins)
        case default; call assignment(p)
        end select
    end subroutine
    subroutine nullify_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::s,j,n,k,slots(max_allocation_objects)
        ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        call expect(p,'nullify');call expect(p,'(')
        n=0
        do
            if(n==max_allocation_objects)then
                call error(p,'NULLIFY object limit exceeded');return
            end if
            s=find_symbol(p,peek(p))
            if(s<1)then
                call error(p,'NULLIFY requires whole POINTER objects');return
            end if
            if(.not.p%prog%symbols(s)%is_pointer.or.p%prog%symbols(s)%dummy_intent==1.or. &
               is_derived_type(p%prog%symbols(s)%typ).or.valid_optional_owned_integer_pointer_dummy(p%prog,s).or. &
               valid_local_complex_pointer(p%prog,s,p%scope))then
                call error(p,'NULLIFY requires a reassociable POINTER');return
            end if
            if(module_numeric_owner_slot(p%prog,s).and..not.module_numeric_owner_access(p%prog,s,p%scope))then
                call error(p,'An imported module POINTER permits pointee data only');return
            end if
            if(any(slots(:n)==s))then
                call error(p,'NULLIFY contains a repeated POINTER');return
            end if
            n=n+1;slots(n)=s
            p%p=p%p+1
            if(.not.take(p,','))exit
        end do
        call expect(p,')');call finish_line(p)
        if(p%diag%code/=0)return
        if(n>1)then
            do k=1,n
                if((.not.module_numeric_owner_access(p%prog,slots(k),p%scope).and. &
                    .not.required_real_pointer_dummy(p%prog,slots(k))).or.p%lexical_block/=0)then
                    call error(p,'Grouped NULLIFY requires checked owned POINTERs');return
                end if
            end do
        end if
        ins%op=op_nullify
        do k=1,n
            ins%symbol=slots(k);j=emit(p,ins)
            if(p%diag%code/=0)return
        end do
    end subroutine
    subroutine pointer_assignment(p,s,line,col)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s,line,col
        type(instruction_t)::ins
        type(expr_t)::null_expr
        integer::a,t,j
        if(.not.p%prog%symbols(s)%is_pointer) then
            call error(p,'Pointer association requires a whole POINTER lhs');return
        end if
        if(valid_readonly_owned_view_variable(p%prog,s,p%scope).or.valid_series_view_local(p%prog,s,p%scope))then
            a=expression(p,0)
            if(p%diag%code/=0)return
            ins%op=op_pointer_assign;ins%symbol=s;ins%a=a;ins%line=line;ins%column=col
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_readonly_owned_view_association(p%prog,ins).and. &
               .not.valid_series_view_association(p%prog,ins))then
                call error(p,'Record view association requires a bare nested allocated array of the read-only owning dummy');return
            end if
            call finish_line(p)
            j=emit(p,ins)
            return
        end if
        if(module_real_pointer_slot(p%prog,s))then
            a=expression(p,0)
            if(p%diag%code/=0)return
            ins=instruction_t(op=op_pointer_assign,symbol=s,a=a,line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
            if(.not.valid_numeric_pointer_result_assignment(p%prog,ins).and.residual_borrow_target(p%prog,ins)==0)then
                call error(p,'Module REAL POINTER requires an exclusive same-owner resize; alias association is unsupported')
                return
            end if
            call finish_line(p)
            j=emit(p,ins)
            return
        end if
        if(module_integer_pointer_slot(p%prog,s))then
            a=expression(p,0)
            if(p%diag%code/=0)return
            ins=instruction_t(op=op_pointer_assign,symbol=s,a=a,line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
            if(.not.valid_module_integer_column_view(p%prog,ins).and. &
               .not.valid_numeric_pointer_result_assignment(p%prog,ins))then
                call error(p,'Saved module INTEGER POINTER requires a contiguous column view or exact owner resize');return
            end if
            call finish_line(p)
            j=emit(p,ins)
            return
        end if
        if(valid_local_complex_pointer(p%prog,s,p%scope))then
            a=expression(p,0)
            if(p%diag%code/=0)return
            ins=instruction_t(op=op_pointer_assign,symbol=s,a=a,line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
            if(.not.valid_complex_target_snapshot_association(p%prog,ins))then
                call error(p,'Local COMPLEX POINTER association requires a whole matching OPTIONAL TARGET dummy');return
            end if
            call finish_line(p)
            j=emit(p,ins)
            return
        end if
        if(valid_owned_record_pointer_symbol(p%prog,s,p%scope).or.owned_intrinsic_pointer_dummy(p%prog,s).or. &
           valid_numeric_pointer_result(p%prog,s,p%scope).or.valid_numeric_resize_dummy(p%prog,s,p%scope))then
            call error(p,'Owned POINTER does not support alias association');return
        end if
        if(take(p,'null')) then
            null_expr=expr_t(kind=ex_call,op='null',line=p%tokens(p%p-1)%line, &
                column=p%tokens(p%p-1)%column)
            allocate(null_expr%args(0));call expect(p,'(');call expect(p,')')
            a=add_expr(p,null_expr)
        else
            a=expression(p,0)
            if(p%diag%code/=0) return
            associate(e=>p%prog%expressions(a))
            if(e%kind==ex_user_call)then
                ins=instruction_t(op=op_pointer_assign,symbol=s,a=a,line=line,column=col, &
                    scope=p%scope,lexical_block=p%lexical_block)
                if(.not.valid_numeric_pointer_result_assignment(p%prog,ins))then
                    call error(p,'Pointer result association requires a matching direct MAIN assignment');return
                end if
                call finish_line(p)
                j=emit(p,ins)
                return
            end if
            if(e%parenthesized.or.(e%kind/=ex_variable.and.e%kind/=ex_section).or.e%rank/=1) then
                call error(p,'Pointer target requires a whole rank-one array or rank-one section');return
            end if
            if(p%prog%symbols(s)%typ==ty_character.or.p%prog%symbols(s)%rank==2)then
                call error(p,'Private CHARACTER(1) or rank-two numeric POINTER cannot alias storage');return
            end if
            t=e%symbol
            if(t<1) then
                call error(p,'Pointer target lacks a variable binding');return
            end if
            if(e%typ/=p%prog%symbols(s)%typ.or.e%real_kind/=p%prog%symbols(s)%real_kind) then
                call error(p,'Pointer association requires matching type and kind');return
            end if
            if(module_integer_pointer_slot(p%prog,t))then
                call error(p,'A saved module POINTER cannot escape as an alias target');return
            end if
            if(p%prog%symbols(t)%is_pointer) then
                if(e%kind/=ex_variable)then
                    ins%op=op_pointer_assign;ins%symbol=s;ins%a=a;ins%line=line;ins%column=col
                    ins%scope=p%scope;ins%lexical_block=p%lexical_block
                    if(.not.valid_pointer_section_association(p%prog,ins))then
                        call error(p,'Pointer-to-pointer association requires a whole variable or a matching local rank-one numeric section')
                        return
                    end if
                end if
            else if(p%prog%symbols(t)%is_allocatable)then
                if(.not.valid_main_allocatable_pointer_row(p%prog,s,a,p%scope,p%lexical_block).and. &
                   (.not.valid_allocatable_pointer_target(p%prog,s,t,p%scope).or.p%lexical_block/=0.or. &
                   e%kind/=ex_section.or..not.e%triplet(1).or.any(e%triplet(2:)).or. &
                   e%left/=0.or.e%right/=0.or.e%stride/=0.or.e%left2==0.or. &
                   e%right2/=0.or.e%stride2/=0.or.e%left3/=0.or.e%right3/=0.or.e%stride3/=0)) then
                    call error(p,'Pointer association requires a fixed TARGET or a supported local ALLOCATABLE TARGET section')
                    return
                end if
            else
                if(.not.p%prog%symbols(t)%is_target.or. &
                   p%prog%symbols(t)%scope<0.or.p%prog%symbols(t)%rank>2.or. &
                   (p%prog%symbols(t)%is_automatic.and..not.local_automatic_pointer_target(p,s,t,p%scope))) &
                    call error(p,'Pointer association requires nonallocatable rank-one/two TARGET')
            end if
            end associate
        end if
        call finish_line(p)
        ins%op=op_pointer_assign;ins%symbol=s;ins%a=a;ins%line=line;ins%column=col;j=emit(p,ins)
    end subroutine
    subroutine allocation_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins,objects(max_allocation_objects)
        integer::s,d,lo,hi,j,a,t,n,first
        logical::has_options
        character(63)::option
        has_options=.false.
        ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        ins%op=op_allocate
        if(take(p,'deallocate')) then
            ins%op=op_deallocate
        else
            call expect(p,'allocate')
        end if
        call expect(p,'(')
        if(p%tokens(p%p+1)%text=='%')then
            call component_array_allocation(p,ins);return
        end if
        if(ins%op==op_allocate.and.take(p,'character')) then
            call expect(p,'(')
            if(peek(p)=='len'.and.p%tokens(p%p+1)%text=='=') p%p=p%p+2
            ins%b=section_integer(p)
            call expect(p,')');call expect(p,'::')
        end if
        if(p%tokens(p%p+1)%text=='%')then
            call component_array_allocation(p,ins);return
        end if
        n=0
        do
        if(n==max_allocation_objects) then
            call error(p,'Allocation object limit exceeded (64)');return
        end if
        s=find_symbol(p,peek(p))
        if(s==0) then
            call error(p,'Allocation requires a declared ALLOCATABLE array');return
        end if
        if((.not.p%prog%symbols(s)%is_allocatable.and..not.valid_owned_record_pointer_symbol(p%prog,s,p%scope).and. &
            .not.owned_intrinsic_pointer_dummy(p%prog,s).and. &
            .not.valid_numeric_pointer_result(p%prog,s,p%scope).and..not.valid_numeric_resize_dummy(p%prog,s,p%scope).and. &
            .not.(p%scope==0.and.valid_main_numeric_pointer_owner(p%prog,s)).and. &
            .not.valid_local_complex_pointer(p%prog,s,p%scope).and. &
            .not.module_numeric_owner_access(p%prog,s,p%scope).and. &
            .not.(ins%op==op_deallocate.and.scoped_path_release_slot(p%prog,s,p%scope))).or. &
           p%prog%symbols(s)%dummy_intent==1) then
            call error(p,'Allocation requires a writable ALLOCATABLE array');return
        end if
        if(is_derived_type(p%prog%symbols(s)%typ).and.p%prog%symbols(s)%scope/=p%scope) then
            call error(p,'Derived allocation requires current-scope ownership');return
        end if
        if(ins%b/=0.and..not.p%prog%symbols(s)%deferred_character) then
            call error(p,'Typed ALLOCATE requires a deferred-length CHARACTER array');return
        end if
        if(ins%op==op_allocate.and.p%prog%symbols(s)%deferred_character.and.ins%b==0) then
            call error(p,'Deferred CHARACTER ALLOCATE requires CHARACTER(LEN=...) type specification');return
        end if
        if(n>0) then
            do j=1,n
                if(objects(j)%symbol==s) then
                    call error(p,'Allocation list contains a repeated object');return
                end if
            end do
        end if
        ins%symbol=s;p%p=p%p+1
        if(allocated(ins%items)) deallocate(ins%items)
        allocate(ins%items(0))
        if(ins%op==op_allocate.and.p%prog%symbols(s)%rank>0) then
            call expect(p,'(')
            do d=1,p%prog%symbols(s)%rank
                hi=section_integer(p);lo=0
                if(take(p,':')) then
                    lo=hi;hi=section_integer(p)
                end if
                if(p%diag%code/=0) return
                ins%items=[ins%items,lo,hi]
                if(d<p%prog%symbols(s)%rank) call expect(p,',')
            end do
            call expect(p,')')
        end if
        n=n+1;objects(n)=ins
        if(.not.take(p,',')) exit
        if((peek(p)=='stat'.or.peek(p)=='errmsg').and.p%tokens(p%p+1)%text=='=') then
            has_options=.true.;exit
        end if
        if((peek(p)=='source'.or.peek(p)=='mold').and. &
           p%tokens(p%p+1)%text=='=') then
            call error(p,'Allocation SOURCE/MOLD options are unsupported');return
        end if
        end do
        if(has_options)then
            do
                option=peek(p)
                if(option/='stat'.and.option/='errmsg')then
                    call error(p,'Allocation supports STAT and ERRMSG options only');return
                end if
                if((option=='stat'.and.ins%a/=0).or.(option=='errmsg'.and.ins%third/=0))then
                    call error(p,'Repeated allocation option');return
                end if
                p%p=p%p+1;call expect(p,'=');a=expression(p,0)
                if(p%diag%code/=0)return
                t=ty_integer;if(option=='errmsg')t=ty_character
                if(.not.valid_allocation_output(p%prog,a,t,p%scope))then
                    if(option=='errmsg')then
                        call error(p,'ERRMSG requires a whole writable local scalar CHARACTER with fixed or assumed length')
                    else
                        call error(p,'STAT requires a whole writable local scalar INTEGER')
                    end if
                    return
                end if
                t=p%prog%expressions(a)%symbol
                if(any(p%active_do==t))then
                    call error(p,'Allocation status target is an active DO variable');return
                end if
                do j=1,n
                    if(objects(j)%symbol==t)then
                        call error(p,'Allocation status target must not be an allocation object');return
                    end if
                end do
                call check_module_write(p,t)
                if(p%diag%code/=0)return
                if(option=='stat')ins%a=a
                if(option=='errmsg')ins%third=a
                if(.not.take(p,','))exit
            end do
        end if
        call expect(p,')');call finish_line(p)
        if(p%diag%code/=0) return
        first=p%prog%nc+1
        do j=1,n
            objects(j)%a=ins%a;objects(j)%third=ins%third;objects(j)%scope=p%scope
            if(.not.valid_allocation_message(p%prog,objects(j)))then
                call error(p,'ERRMSG allocation bounds must be independent of status variables and user functions');return
            end if
            if(n>1) then
                objects(j)%c=n;objects(j)%d=j;objects(j)%target=first+n
            end if
            if((p%scope==0.and.valid_main_numeric_pointer_owner(p%prog,objects(j)%symbol)).or. &
               valid_numeric_pointer_result(p%prog,objects(j)%symbol,p%scope).or. &
               valid_numeric_resize_dummy(p%prog,objects(j)%symbol,p%scope).or. &
               valid_local_complex_pointer(p%prog,objects(j)%symbol,p%scope).or. &
               module_numeric_owner_access(p%prog,objects(j)%symbol,p%scope).or.scoped_path_release_member(p%prog,objects(j)).or. &
               required_real_pointer_dummy(p%prog,objects(j)%symbol))then
                objects(j)%lexical_block=p%lexical_block
                if(.not.valid_numeric_pointer_allocation(p%prog,objects(j)))then
                    call error(p,'Numeric POINTER allocation requires one bounded object and optional STAT');return
                end if
            else if(valid_owned_record_pointer_symbol(p%prog,objects(j)%symbol,p%scope).or. &
               valid_optional_owned_integer_pointer_dummy(p%prog,objects(j)%symbol))then
                objects(j)%lexical_block=p%lexical_block
                if(.not.valid_owned_pointer_allocation(p%prog,objects(j)))then
                    call error(p,'Owned record POINTER allocation requires one bounded object without options');return
                end if
            end if
            a=emit(p,objects(j))
            if(p%diag%code/=0) return
        end do
        if(n>1) then
            if(.not.valid_allocation_group(p%prog,first))then
                if(ins%third/=0)then
                    call error(p,'Multi-object allocation bounds must not reference its objects or status variables, or call user functions')
                else
                    call error(p,'Multi-object allocation bounds must not reference its objects or STAT, or call user functions')
                end if
            end if
            if(ins%a/=0) call check_module_write(p,p%prog%expressions(ins%a)%symbol)
        end if
    end subroutine
    subroutine component_array_allocation(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer::s,t,c,j,lo,hi,pc,n,first,k,ios,owner_line,owner_column
        type(instruction_t),allocatable::objects(:)
        allocate(objects(max_allocation_objects),stat=ios)
        if(ios/=0)then
            call error(p,'Component allocation list storage exhausted');return
        end if
        n=0
        do
        if(n==max_allocation_objects)then
            call error(p,'Allocation object limit exceeded (64)');return
        end if
        if(p%tokens(p%p+1)%text/='%')then
            call error(p,'Component ALLOCATE list requires component objects without options');return
        end if
        s=find_symbol(p,peek(p))
        if(s<1)then
            call error(p,'Component allocation requires a declared scalar record');return
        end if
        t=p%prog%symbols(s)%typ-ty_derived_base
        if(t<1.or.t>p%prog%nt.or.p%prog%symbols(s)%rank/=0.or.p%prog%symbols(s)%dummy_intent==1.or. &
           p%prog%symbols(s)%is_optional.or.p%prog%symbols(s)%is_pointer.or.p%prog%symbols(s)%is_allocatable.or. &
           p%prog%symbols(s)%scope/=p%scope)then
            call error(p,'Component allocation requires a writable owned scalar record');return
        end if
        owner_line=p%tokens(p%p)%line;owner_column=p%tokens(p%p)%column
        call check_module_write(p,s)
        p%p=p%p+1;call expect(p,'%')
        c=find_component(p,p%prog%symbols(s)%typ,peek(p))
        if(p%diag%code/=0)return
        if(owned_array_selector_follows(p))then
            if(n/=0.or.ins%b/=0)then
                call error(p,'Element-owned ALLOCATE/DEALLOCATE requires one object without type spec or options');return
            end if
            call element_owned_allocation(p,ins,s,owner_line,owner_column)
            return
        end if
        if(.not.p%prog%derived_types(t)%component_allocatable(c))then
            call error(p,'Component is not ALLOCATABLE');return
        end if
        if(ins%op==op_allocate)then
            if(p%prog%derived_types(t)%component_deferred_character(c))then
                if(ins%b==0)then
                    call error(p,'Deferred CHARACTER component ALLOCATE requires CHARACTER(LEN=expression)::');return
                end if
            else if(ins%b/=0)then
                call error(p,'Typed component ALLOCATE requires deferred-length CHARACTER');return
            end if
        end if
        p%p=p%p+1;ins%symbol=s;ins%component=c
        if(allocated(ins%items))deallocate(ins%items)
        allocate(ins%items(0))
        if(ins%op==op_allocate)then
            call expect(p,'(')
            do j=1,p%prog%derived_types(t)%component_ranks(c)
                hi=section_integer(p);lo=0
                if(take(p,':'))then
                    lo=hi;hi=section_integer(p)
                end if
                if(p%diag%code/=0)return
                ins%items=[ins%items,lo,hi]
                if(j<p%prog%derived_types(t)%component_ranks(c))call expect(p,',')
            end do
            call expect(p,')')
        end if
        do k=1,n
            if(objects(k)%symbol==s.and.objects(k)%component==c)then
                call error(p,'Component allocation list contains a repeated object');return
            end if
        end do
        n=n+1;objects(n)=ins
        if(.not.take(p,','))exit
        if(ins%op/=op_allocate)then
            call error(p,'Component DEALLOCATE supports one object without options');return
        end if
        end do
        call expect(p,')');call finish_line(p)
        if(p%diag%code/=0)return
        first=p%prog%nc+1
        do k=1,n
            if(n>1)then
                objects(k)%c=n;objects(k)%d=k;objects(k)%target=first+n
            end if
            pc=emit(p,objects(k))
            if(p%diag%code/=0)return
        end do
        if(n>1)then
            if(.not.valid_component_allocation_group(p%prog,first))then
                call error(p,'Component ALLOCATE bounds and length require independent scalar INTEGER expressions without user calls');return
            end if
        end if
    end subroutine
    logical function owned_array_selector_follows(p) result(found)
        type(parser_t),intent(in)::p
        integer::j,depth
        found=.false.
        if(p%tokens(p%p+1)%text/='(')return
        depth=0
        do j=p%p+1,p%n-1
            if(p%tokens(j)%kind==tk_eol) return
            if(p%tokens(j)%kind/=tk_op)cycle
            if(p%tokens(j)%text=='(')depth=depth+1
            if(p%tokens(j)%text==')')depth=depth-1
            if(depth/=0)cycle
            found=p%tokens(j+1)%text=='%'
            return
        end do
    end function
    subroutine element_owned_allocation(p,ins,s,line,column)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer,intent(in)::s,line,column
        type(expr_t)::base
        integer::owner,lo,hi,pc
        call set_variable_expr(p,s,base)
        base%line=line;base%column=column
        owner=add_expr(p,base)
        if(p%diag%code/=0)return
        ins%a=derived_component_suffix(p,owner,stop_at_owned_array=.true.)
        if(p%diag%code/=0)return
        ins%symbol=s;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(ins%op==op_allocate)then
            ins%op=op_allocate_owned_component
            call expect(p,'(')
            lo=0;hi=section_integer(p)
            if(p%diag%code/=0)return
            if(take(p,':'))then
                lo=hi;hi=section_integer(p)
            end if
            call expect(p,')')
            ins%items=[lo,hi]
        else
            ins%op=op_deallocate_owned_component
            ins%items=[integer::]
        end if
        if(p%diag%code/=0)return
        if(.not.valid_element_owned_allocation(p%prog,ins))then
            call error(p,'Element-owned allocation requires one private record-array descriptor and independent integer bounds');return
        end if
        call expect(p,')')
        call finish_line(p)
        if(p%diag%code/=0)return
        pc=emit(p,ins)
    end subroutine
    subroutine call_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        type(expr_t)::e
        character(63)::name
        integer::j,s,b,t,base,a
        ins%op=op_call; ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
        p%p=p%p+1
        ! Resolve data shadowing before either intrinsic or user CALL dispatch.
        ! A type-bound CALL keeps its existing object-component path.
        if(p%p<1.or.p%p>=p%n)then
            call fail(p%diag,'Expected procedure name after CALL');return
        end if
        if(p%tokens(p%p)%kind==tk_eol.or.p%tokens(p%p)%kind==tk_eof)then
            call error(p,'Expected procedure name after CALL');return
        end if
        s=find_symbol(p,peek(p))
        if(s/=0)then
            if(p%prog%symbols(s)%typ==ty_callback)then
                call invoke_callback_statement(p,ins,s);return
            end if
            if(p%tokens(p%p+1)%text/='%')then
                select case(peek(p))
                case('getcwd','get_command_argument','get_environment_variable','date_and_time', &
                     'system_clock','cpu_time','move_alloc','mvbits','random_init','random_seed')
                    ! These established paths below already reject data shadowing
                    ! with intrinsic-specific diagnostics and source positions.
                case default
                    call error(p,'CALL target is a data object, not a procedure');return
                end select
            end if
        end if
        if(peek(p)=='random_number') then
            p%p=p%p+1;call random_number_statement(p,ins);return
        end if
        if(peek(p)=='deallocate')then
            call read_construct_name(p,name)
        else
            call read_name(p,name)
        end if
        if(take(p,'%')) then
            s=find_symbol(p,trim(name))
            if(s==0) then
                call error(p,'Type-bound CALL requires a declared object');return
            end if
            t=p%prog%symbols(s)%typ-ty_derived_base
            b=find_binding(p,p%prog%symbols(s)%typ,peek(p));if(p%diag%code/=0) return
            base=add_expr(p,expr_t(kind=ex_variable,typ=p%prog%symbols(s)%typ,symbol=s, &
                line=ins%line,column=ins%column+5))
            e%symbol=p%prog%derived_types(t)%binding_procedures(b)
            p%p=p%p+1;call expect(p,'(');call actual_arguments(p,e,'',base)
            call user_call_type(p,e,.true.)
            ins%symbol=e%symbol;ins%items=e%args;ins%bound_type=t;ins%bound_binding=b
            call finish_line(p);j=emit(p,ins);return
        end if
        e%generic_id=find_generic(p,trim(name))
        if(e%generic_id==0) e%symbol=find_procedure(p,trim(name),allow_public_export=.true.,allow_external=.true.)
        if(p%diag%code/=0) return
        if(name=='getcwd'.or.name=='get_command_argument') then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0) return
            if(s/=0) then
                call error(p,'Process query is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0) then
                call process_query_statement(p,ins,trim(name));return
            end if
        end if
        if(name=='get_environment_variable')then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0)return
            if(s/=0)then
                call error(p,'GET_ENVIRONMENT_VARIABLE is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0)then
                call environment_query_statement(p,ins);return
            end if
        end if
        if(name=='date_and_time')then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0)return
            if(s/=0)then
                call error(p,'DATE_AND_TIME is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0)then
                call date_and_time_statement(p,ins);return
            end if
        end if
        if(name=='system_clock'.or.name=='cpu_time')then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0)return
            if(s/=0)then
                call error(p,'Timing intrinsic is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0)then
                call timing_query_statement(p,ins,trim(name));return
            end if
        end if
        if(name=='move_alloc') then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0) return
            if(s/=0) then
                call error(p,'MOVE_ALLOC is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0) then
                call move_alloc_statement(p,ins);return
            end if
        end if
        if(name=='mvbits') then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0)return
            if(s/=0)then
                call error(p,'MVBITS is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0)then
                call mvbits_statement(p,ins);return
            end if
        end if
        if(name=='random_init') then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0)return
            if(s/=0)then
                call error(p,'RANDOM_INIT is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0)then
                call random_init_statement(p,ins);return
            end if
        end if
        if(name=='random_seed') then
            s=find_symbol(p,trim(name))
            if(p%diag%code/=0) return
            if(s/=0) then
                call error(p,'RANDOM_SEED is shadowed by a data declaration');return
            end if
            if(e%symbol==0.and.e%generic_id==0) then
                call random_seed_statement(p,ins);return
            end if
        end if
        if(e%symbol==0.and.e%generic_id==0) then
            if(name=='system')then
                call disabled_system_statement(p,ins);return
            end if
            call error(p,'Unknown or inaccessible subroutine: '//trim(name)); return
        end if
        if(take(p,'(')) then
            p%integer_projection_parse=.true.; p%record_gather_call_parse=.true.
            call actual_arguments(p,e,trim(name),allow_main_matrix=.true.)
            p%integer_projection_parse=.false.; p%record_gather_call_parse=.false.
        else
            allocate(e%args(0))
            if(e%generic_id>0) call select_generic(p,e,[integer::],[character(63)::])
        end if
        if(p%diag%code/=0)return
        ins%generic_id=e%generic_id
        ins%symbol=e%symbol;ins%items=e%args
        ins%scope=p%scope;ins%lexical_block=p%lexical_block
        call user_call_type(p,e,.true.,source_call=ins)
        if(p%diag%code/=0)return
        if(standalone_external_procedure(p%prog%procedures(ins%symbol)))then
            if(.not.valid_standalone_external_call(p%prog,ins,require_scoped_callback_body=.false.).and. &
               .not.valid_legacy_mixed_nested_call(p%prog,ins,require_effects=.false.).and. &
               .not.valid_named_matrix_forward_call(p%prog,ins,0,p%scope,require_effects=.false.).and. &
               .not.valid_legacy_integer_matrix_output_call(p%prog,ins,require_effects=.false.).and. &
               .not.valid_legacy_real_swap_call(p%prog,ins,require_effects=.false.))then
                call error(p,'External CALL requires matching scalar slots and distinct definable writable arguments');return
            end if
        end if
        do j=1,size(ins%items)
            a=ins%items(j)
            if(a<1.or.a>p%prog%ne)cycle
            if(.not.valid_flat_record_gather(p%prog,a).and..not.valid_out_record_gather(p%prog,a))cycle
            if(j/=1.or..not.valid_record_prefix_copy_call(p%prog,ins))then
                call error(p,'Record gather requires a checked readonly copy CALL with matching OUT');return
            end if
        end do
        do j=1,size(ins%items)
            a=ins%items(j)
            if(a<=0)cycle
            if(.not.valid_main_host_matrix_reference(p%prog,a))cycle
            if(.not.valid_main_host_matrix_call_use(p%prog,ins,j).and. &
               .not.valid_main_host_out_column_call(p%prog,ins,j))then
                call error(p,'Main-host array actual requires a matching required assumed-shape INTENT(IN) module subroutine dummy');return
            end if
        end do
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine disabled_system_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        integer::j
        ins%op=op_disabled_system;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        call expect(p,'(')
        if(p%diag%code/=0)return
        ins%a=expression(p,0)
        if(p%diag%code/=0)return
        call expect(p,')')
        if(p%diag%code/=0)return
        if(.not.valid_disabled_system(p%prog,ins))then
            call error(p,'Disabled SYSTEM requires one positional scalar CHARACTER expression in a supported context');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine environment_query_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j,s
        if(p%scope>0)then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple)then
                call error(p,'GET_ENVIRONMENT_VARIABLE is forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        call expect(p,'(');call actual_arguments(p,e,'get_environment_variable')
        if(p%diag%code/=0)return
        ins%op=op_environment_query;ins%scope=p%scope;ins%lexical_block=p%lexical_block;ins%items=e%args
        if(.not.valid_environment_query(p%prog,ins))then
            call error(p,'GET_ENVIRONMENT_VARIABLE requires bounded CHARACTER NAME, distinct whole writable outputs and scalar LOGICAL TRIM_NAME');return
        end if
        do j=2,4
            if(ins%items(j)==0)cycle
            s=p%prog%expressions(ins%items(j))%symbol
            if(any(p%active_do==s))then
                call error(p,'GET_ENVIRONMENT_VARIABLE cannot modify an active DO counter');return
            end if
            call check_module_write(p,s)
            if(p%diag%code/=0)return
        end do
        call finish_line(p)
        if(p%diag%code/=0)return
        j=emit(p,ins)
    end subroutine
    subroutine date_and_time_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j,s
        if(p%scope>0)then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple)then
                call error(p,'DATE_AND_TIME is forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        ins%op=op_date_and_time;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(take(p,'('))then
            call actual_arguments(p,e,'date_and_time')
        else
            allocate(e%args(4),source=0)
        end if
        if(p%diag%code/=0)return
        ins%items=e%args
        if(.not.valid_date_and_time(p%prog,ins))then
            call error(p,'DATE_AND_TIME requires distinct whole writable fixed CHARACTER outputs and INTEGER vector (at least 8)');return
        end if
        do j=1,4
            if(ins%items(j)==0)cycle
            s=p%prog%expressions(ins%items(j))%symbol
            if(any(p%active_do==s))then
                call error(p,'DATE_AND_TIME cannot modify an active DO counter');return
            end if
            call check_module_write(p,s)
            if(p%diag%code/=0)return
        end do
        call finish_line(p)
        if(p%diag%code/=0)return
        j=emit(p,ins)
    end subroutine
    subroutine timing_query_statement(p,ins,name)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        character(*),intent(in)::name
        type(expr_t)::e
        integer::j,s
        if(p%scope>0)then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple)then
                call error(p,'Timing inquiries are forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        ins%op=op_timing_query;ins%scope=p%scope;ins%lexical_block=p%lexical_block;ins%d=1
        if(name=='cpu_time')ins%d=2
        if(take(p,'('))then
            call actual_arguments(p,e,name)
        else if(ins%d==1)then
            allocate(e%args(3),source=0)
        else
            allocate(e%args(0))
        end if
        if(p%diag%code/=0)return
        ins%items=e%args
        if(.not.valid_timing_query(p%prog,ins))then
            call error(p,'Timing inquiry requires distinct whole writable supported-kind scalar outputs; INTEGER kinds must agree');return
        end if
        do j=1,size(ins%items)
            if(ins%items(j)==0)cycle
            s=p%prog%expressions(ins%items(j))%symbol
            if(any(p%active_do==s))then
                call error(p,'Timing inquiry cannot modify an active DO counter');return
            end if
            call check_module_write(p,s)
            if(p%diag%code/=0)return
        end do
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine move_alloc_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j,s
        call expect(p,'(');call actual_arguments(p,e,'move_alloc')
        if(p%diag%code/=0) return
        ins%op=op_move_alloc;ins%scope=p%scope;ins%items=e%args
        do j=1,size(ins%items)
            if(ins%items(j)<1.or.ins%items(j)>p%prog%ne)cycle
            if(is_derived_type(p%prog%expressions(ins%items(j))%typ)) then
                call error(p,'MOVE_ALLOC does not support derived arrays');return
            end if
        end do
        if(.not.valid_move_alloc(p%prog,ins)) then
            call error(p,'MOVE_ALLOC requires distinct whole writable allocatables of matching type, kind and rank');return
        end if
        do j=1,2
            s=p%prog%expressions(ins%items(j))%symbol
            call check_module_write(p,s)
            if(p%diag%code/=0) return
        end do
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine process_query_statement(p,ins,name)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        character(*),intent(in)::name
        type(expr_t)::e
        integer::j,s,first
        if(p%scope>0) then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple) then
                call error(p,'Process query is forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        call expect(p,'(');call actual_arguments(p,e,name)
        if(p%diag%code/=0) return
        ins%op=op_process_query;ins%scope=p%scope;ins%lexical_block=p%lexical_block;ins%items=e%args;ins%d=1;first=1
        if(name=='get_command_argument') then
            ins%d=2;first=2
        end if
        if(.not.valid_process_query(p%prog,ins)) then
            call error(p,'Process query requires default INTEGER controls and distinct local outputs (VALUE may be an owned CHARACTER vector element)');return
        end if
        do j=first,size(ins%items)
            if(ins%items(j)==0) cycle
            s=p%prog%expressions(ins%items(j))%symbol
            if(any(p%active_do==s)) then
                call error(p,'Process query cannot modify an active DO counter');return
            end if
        end do
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine mvbits_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j,s
        call expect(p,'(');call actual_arguments(p,e,'mvbits')
        if(p%diag%code/=0)return
        if(size(e%args)/=5)then
            call error(p,'MVBITS requires FROM, FROMPOS, LEN, TO and TOPOS');return
        end if
        ins%op=op_mvbits;ins%scope=p%scope
        ins%a=e%args(1);ins%b=e%args(2);ins%c=e%args(3);ins%d=e%args(4);ins%third=e%args(5)
        s=p%prog%expressions(ins%d)%symbol;ins%symbol=s
        if(.not.valid_mvbits(p%prog,ins))then
            call error(p,'MVBITS requires same-kind INTEGER4/8 FROM/TO, scalar INTEGER4/8 controls and writable whole scalar TO');return
        end if
        if(any(p%active_do==s))then
            call error(p,'MVBITS cannot modify an active DO variable');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine random_init_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j
        call expect(p,'(');call actual_arguments(p,e,'random_init')
        if(p%diag%code/=0)return
        if(size(e%args)/=2)then
            call error(p,'RANDOM_INIT requires REPEATABLE and IMAGE_DISTINCT');return
        end if
        ins%op=op_random_init;ins%scope=p%scope;ins%a=e%args(1);ins%b=e%args(2)
        if(.not.valid_random_init(p%prog,ins))then
            call error(p,'RANDOM_INIT requires scalar default LOGICAL controls outside PURE or SIMPLE procedures');return
        end if
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine random_seed_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::j,s
        if(p%scope>0) then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple) then
                call error(p,'RANDOM_SEED is forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        if(take(p,'(')) then
            call actual_arguments(p,e,'random_seed')
            if(p%diag%code/=0)return
            ! Keep the established no-argument instruction representation.
            if(any(e%args/=0))ins%items=e%args
        end if
        ins%op=op_random_seed;ins%scope=p%scope;ins%lexical_block=p%lexical_block
        if(.not.valid_random_seed(p%prog,ins))then
            call error(p,'RANDOM_SEED requires supported default INTEGER SIZE, PUT or GET arguments');return
        end if
        if(allocated(ins%items))then
            do j=1,3,2
                if(ins%items(j)==0)cycle
                s=p%prog%expressions(ins%items(j))%symbol
                if(any(p%active_do==s))then
                    call error(p,'RANDOM_SEED cannot modify an active DO counter');return
                end if
                call check_module_write(p,s)
                if(p%diag%code/=0)return
            end do
        end if
        call finish_line(p)
        if(p%diag%code/=0)return
        j=emit(p,ins)
    end subroutine
    subroutine random_number_statement(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        type(expr_t)::e
        integer::a,s,j
        if(p%scope>0) then
            if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple) then
                call error(p,'RANDOM_NUMBER is forbidden in PURE or SIMPLE procedures');return
            end if
        end if
        call expect(p,'(');call actual_arguments(p,e,'random_number')
        if(p%diag%code/=0) return
        if(size(e%args)/=1) then
            call error(p,'RANDOM_NUMBER requires one HARVEST argument');return
        end if
        a=e%args(1);s=p%prog%expressions(a)%symbol
        associate(target=>p%prog%expressions(a))
        if(target%parenthesized.or.(target%kind/=ex_variable.and. &
           target%kind/=ex_element.and.target%kind/=ex_section)) then
            call error(p,'RANDOM_NUMBER requires a writable variable, element or section');return
        end if
        if(target%typ/=ty_real) then
            call error(p,'RANDOM_NUMBER HARVEST must be REAL');return
        end if
        end associate
        if(p%prog%symbols(s)%is_parameter.or.p%prog%symbols(s)%dummy_intent==1) then
            call error(p,'RANDOM_NUMBER cannot modify PARAMETER or INTENT(IN)');return
        end if
        ins%op=op_random_number;ins%symbol=s;ins%a=a
        call finish_line(p);j=emit(p,ins)
    end subroutine
    subroutine assignment_types(p,left,right)
        type(parser_t),intent(inout)::p
        integer,intent(in)::left,right
        if(left==right) return
        if(numeric(left).and.numeric(right)) return
        call error(p,'Incompatible assignment types')
    end subroutine
    pure logical function numeric(t)
        integer,intent(in)::t
        numeric=t==ty_integer.or.t==ty_real.or.t==ty_complex
    end function
    subroutine contained_main_row_assignment(p,s,line,col)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s,line,col
        type(instruction_t)::ins
        type(expr_t)::e
        integer::m,x,roots(2),j,l,c
        p%p=p%p+2
        m=contained_main_row_symbol(p%prog,peek(p),p%scope)
        if(p%tokens(p%p)%kind/=tk_name.or.m==0)goto 900
        if(.not.valid_allocatable_pointer_target(p%prog,s,m,0))goto 900
        p%p=p%p+1
        call expect(p,'(')
        do j=1,2
            if(p%diag%code/=0)return
            x=contained_main_row_symbol(p%prog,peek(p),p%scope)
            if(p%tokens(p%p)%kind/=tk_name.or.x==0)goto 900
            if(.not.host_symbol_visible(p%prog,x,p%scope).or.p%prog%symbols(x)%typ/=ty_integer.or. &
                p%prog%symbols(x)%rank/=0)goto 900
            l=p%tokens(p%p)%line;c=p%tokens(p%p)%column
            e=expr_t(kind=ex_variable,typ=ty_integer,real_kind=p%prog%symbols(x)%real_kind,symbol=x,line=l,column=c)
            roots(j)=add_expr(p,e)
            if(p%diag%code/=0)return
            p%p=p%p+1
            if(j==1)then
                call expect(p,',')
                call expect(p,':')
            end if
        end do
        call expect(p,')')
        call finish_line(p)
        if(p%diag%code/=0)return
        e=expr_t(kind=ex_section,typ=ty_real,real_kind=p%prog%symbols(m)%real_kind,symbol=m,rank=1,extent=-1_int64, &
            left=roots(1),right2=roots(2),line=p%prog%expressions(roots(1))%line,column=p%prog%expressions(roots(1))%column, &
            triplet=[.false.,.true.,.false.])
        ! Deliberately emit the exact guarded occurrence without general
        ! array host visibility. All other syntax still uses ADD_EXPR.
        if(p%prog%ne==size(p%prog%expressions))call grow_expressions(p)
        if(p%diag%code/=0)return
        if(p%prog%ne>=max_expressions)goto 900
        p%prog%ne=p%prog%ne+1
        e%scope=p%scope;p%prog%expressions(p%prog%ne)=e
        ins=instruction_t(op=op_pointer_assign,symbol=s,a=p%prog%ne,line=line,column=col,scope=p%scope)
        if(.not.valid_contained_main_row_pointer(p%prog,ins))goto 900
        j=emit(p,ins)
        return
900     call fail(p%diag,'Contained MAIN POINTER association requires a private matching allocatable matrix row prefix',line,col)
    end subroutine

    subroutine parse_main_statement_functions(p)
        type(parser_t),intent(inout)::p
        type(statement_function_t)::f
        integer::k,s,d,n
        if(len_trim(p%prog%name)==0)return
        do while(p%diag%code==0)
            k=p%p
            if(k+4>p%n)return
            if(p%tokens(k)%kind/=tk_name.or.p%tokens(k+1)%text/='(')return
            s=find_symbol(p,peek(p))
            if(s==0)return
            if(p%prog%symbols(s)%rank/=0)return
            if(p%tokens(k+2)%kind/=tk_name.or.p%tokens(k+3)%text/=')'.or.p%tokens(k+4)%text/='=')return
            d=find_symbol(p,p%tokens(k+2)%text)
            if(.not.statement_function_scalar(p%prog,s).or..not.statement_function_scalar(p%prog,d).or. &
               s==d.or.statement_function_slot(p%prog,s)>0.or.statement_function_slot(p%prog,d)>0)then
                call error(p,'Statement function requires a distinct, explicitly declared scalar REAL result and dummy')
                return
            end if
            if(.not.allocated(p%prog%statement_functions))allocate(p%prog%statement_functions(0))
            n=size(p%prog%statement_functions)
            if(n>=max_statement_functions)then
                call error(p,'Too many statement functions in MAIN');return
            end if
            f=statement_function_t(name_symbol=s,dummy=d,line=p%tokens(k)%line,column=p%tokens(k)%column)
            p%p=k+5
            f%body=expression(p,0)
            if(p%diag%code/=0)return
            p%prog%statement_functions=[p%prog%statement_functions,f]
            if(.not.valid_statement_function(p%prog,n+1))then
                call fail(p%diag,'Unsupported statement function body: expected read-only scalar REAL arithmetic on the dummy', &
                    f%line,f%column);return
            end if
            call finish_line(p)
        end do
    end subroutine

    subroutine assignment(p)
        type(parser_t),intent(inout)::p
        integer::s,e,j,line,col,subscript,section,second,third,target_rank,component,target_type,t
        integer(int64)::dims(3)
        type(instruction_t)::ins
        type(expr_t)::base
        logical::part_before_subscript,is_complex_part
        line=p%tokens(p%p)%line; col=p%tokens(p%p)%column
        if(p%tokens(p%p)%kind/=tk_name) then
            call error(p,'Expected supported statement'); return
        end if
        s=find_symbol(p,peek(p))
        if(statement_function_slot(p%prog,s)>0)then
            call error(p,'Statement function name is not an assignment variable');return
        end if
        if(s==0.and.p%lexical_block==0.and.p%tokens(p%p+1)%text=='=>')then
            s=contained_main_row_symbol(p%prog,peek(p),p%scope)
            if(s>0)then
                if(p%prog%symbols(s)%is_pointer)then
                    call contained_main_row_assignment(p,s,line,col)
                    return
                end if
            end if
            s=0
        end if
        ! The host name is otherwise hidden; only an assignment LHS may
        ! introduce it and only for a whole fill or exact full column.
        if(s==0.and.p%diag%code==0)then
            do j=1,p%prog%ns
                if(p%prog%symbols(j)%name/=peek(p))cycle
                if(.not.valid_main_host_matrix_store_symbol(p%prog,j,p%scope,p%lexical_block))cycle
                if(p%tokens(p%p+1)%text/='='.and.p%tokens(p%p+1)%text/='(')exit
                p%p=p%p+1;section=0
                if(take(p,'('))then
                    base=expr_t(kind=ex_section,typ=ty_real,real_kind=8,symbol=j,rank=1,extent=-1_int64, &
                        line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    call expect(p,':');call expect(p,',')
                    if(p%diag%code/=0)return
                    base%left2=section_integer(p)
                    call expect(p,')')
                    if(p%diag%code/=0)return
                    section=add_expr(p,base,main_matrix_store_lhs=.true.)
                    if(p%diag%code/=0)return
                end if
                call expect(p,'=')
                if(p%diag%code/=0)return
                p%main_matrix_metric_rhs=section/=0
                e=expression(p,0)
                p%main_matrix_metric_rhs=.false.
                if(p%diag%code/=0)return
                ins=instruction_t(op=op_assign,symbol=j,a=e,c=section,line=line,column=col, &
                                  scope=p%scope,lexical_block=p%lexical_block)
                if(.not.valid_main_host_matrix_store(p%prog,ins))then
                    call error(p,'MAIN host ALLOCATABLE matrix fill requires a bounded scalar REAL(8) value or conforming column')
                    return
                end if
                call finish_line(p)
                s=emit(p,ins)
                return
            end do
        end if
        if(s==0.and.p%tokens(p%p+1)%kind==tk_op.and.p%tokens(p%p+1)%text=='=') &
            call add_implicit_procedure_scalar(p,p%p,s)
        if(s==0.and.p%diag%code==0)call add_default_main_assignment_scalar(p,s)
        if(s==0) then
            call error(p,'Undeclared variable or unsupported statement: '//peek(p)); return
        end if
        if(p%prog%symbols(s)%is_associate.and..not.any(associate_binding_mode(p%prog,s)==[2,4]))then
            call error(p,'ASSOCIATE names are read-only in this subset');return
        end if
        if(p%prog%symbols(s)%dummy_intent==1) then
            call error(p,'Cannot assign to an INTENT(IN) dummy argument'); return
        end if
        if(p%prog%symbols(s)%is_parameter) then
            call error(p,'Cannot assign to a PARAMETER constant'); return
        end if
        if(any(p%active_do==s)) then
            call error(p,'Cannot assign to an active DO variable'); return
        end if
        p%p=p%p+1
        if(take(p,'=>')) then
            call pointer_assignment(p,s,line,col);return
        end if
        if(p%scope>0.and.p%prog%symbols(s)%is_pointer.and. &
           .not.local_pointer_value(p,s,p%scope).and..not.valid_owned_record_pointer_symbol(p%prog,s,p%scope).and. &
           .not.owned_intrinsic_pointer_dummy(p%prog,s).and. &
           .not.valid_series_writable_view_local(p%prog,s,p%scope).and..not.valid_numeric_pointer_result(p%prog,s,p%scope)) then
            call error(p,'Procedure POINTER pointee assignment is unsupported');return
        end if
        subscript=0; section=0; second=0;third=0;component=0;target_type=p%prog%symbols(s)%typ
        part_before_subscript=.false.
        if(take(p,"%")) then
            if(target_type==ty_complex) then
                part_before_subscript=.true.
                if(p%tokens(p%p+1)%text=='(') then
                    call error(p,'Use z(indices)%re or z(indices)%im for a complex element');return
                end if
            else
                component=find_component(p,target_type,peek(p))
                if(p%diag%code/=0) return
                t=target_type-ty_derived_base
                target_type=p%prog%derived_types(t)%component_types(component)
                if(target_type==ty_real.and.p%tokens(p%p+1)%text=='='.and. &
                   valid_mixed_projection_owner(p%prog,s,p%scope,.true.))then
                    p%p=p%p+2
                    e=expression(p,0)
                    if(p%diag%code/=0)return
                    ins=instruction_t(op=op_assign_mixed_record_real_projection,symbol=s,component=component,a=e, &
                                      line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
                    if(.not.valid_mixed_record_real_projection_store(p%prog,ins))then
                        call error(p,'Projected assignment requires a private REAL(8) field and matching bounded arithmetic')
                        return
                    end if
                    call finish_line(p)
                    if(p%diag%code==0)j=emit(p,ins)
                    return
                end if
                if(is_derived_type(target_type))then
                    if(p%prog%derived_types(t)%component_ranks(component)>0.and.p%tokens(p%p+1)%text=='=')then
                        if(valid_flat_component_copy_owner(p%prog,s,component,p%scope))then
                            p%p=p%p+1
                            call component_array_assignment(p,s,t,component,line,col)
                            return
                        end if
                    end if
                    if(p%tokens(p%p+1)%text=='='.and.type_has_nested_scalar_components(p%prog,t).and. &
                       valid_explicit_record_result_shape(p%prog,s,p%scope))then
                        p%p=p%p+2
                        e=expression(p,0)
                        if(p%diag%code/=0)return
                        ins=instruction_t(op=op_assign_record_result_projection,symbol=s,component=component,a=e, &
                            line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
                        if(.not.valid_record_result_projection(p%prog,ins))then
                            call error(p,'Projected nested record RESULT assignment requires a whole matching required flat INTENT(IN) array')
                            return
                        end if
                        call finish_line(p)
                        if(p%diag%code==0)j=emit(p,ins)
                        return
                    end if
                    if(p%tokens(p%p+1)%text=='='.and.p%prog%derived_types(t)%component_ranks(component)==0.and. &
                       valid_scalar_record_producer(p%prog,p%scope,p%prog%symbols(s)%typ,.true.))then
                        if(p%prog%procedures(p%scope)%result_symbol/=s)then
                            call error(p,'Nested child assignment requires the private function RESULT');return
                        end if
                        p%p=p%p+2
                        e=expression(p,0)
                        if(p%diag%code/=0)return
                        ins=instruction_t(op=op_assign,symbol=s,component=component,a=e,line=line,column=col, &
                            scope=p%scope,lexical_block=p%lexical_block)
                        if(.not.valid_nested_scalar_result_store(p%prog,ins))then
                            call error(p,'Nested RESULT child requires a direct matching flat scalar function result');return
                        end if
                        call finish_line(p)
                        if(p%diag%code==0)j=emit(p,ins)
                        return
                    end if
                    call record_component_field_assignment(p,s,line,col);return
                end if
                p%p=p%p+1
                if(p%prog%derived_types(t)%component_ranks(component)>0)then
                    call component_array_assignment(p,s,t,component,line,col);return
                end if
            end if
        end if
        if(take(p,'(')) then
            subscript=array_subscript(p,s,second,third,allow_logical_scatter=component==0.and..not.part_before_subscript)
            if(p%diag%code/=0) return
            if(p%prog%expressions(subscript)%kind==ex_gather_rows) then
                if((target_type/=ty_logical.and.target_type/=ty_integer.and.target_type/=ty_real).or. &
                   (p%prog%symbols(s)%rank/=1.and.p%prog%symbols(s)%rank/=2).or. &
                   component/=0.or.part_before_subscript)then
                    call error(p,'Vector row gathering is read-only; scatter assignment is unsupported');return
                end if
                section=subscript;subscript=0
            else if(p%prog%expressions(subscript)%kind==ex_section.or. &
               p%prog%expressions(subscript)%kind==ex_substring) then
                section=subscript; subscript=0
            end if
        end if
        if(peek(p)=='(' .and. subscript/=0) then
            block
                type(expr_t)::base_element
                integer::base_root
                base_element%kind=ex_element;base_element%typ=target_type;base_element%symbol=s
                base_element%real_kind=p%prog%symbols(s)%real_kind
                base_element%line=line;base_element%column=col
                base_element%left=subscript;base_element%right=second;base_element%third=third
                base_root=add_expr(p,base_element);p%p=p%p+1
                section=element_substring(p,base_root)
                if(p%diag%code/=0) return
                subscript=0;second=0;third=0
            end block
        end if
        if(is_derived_type(target_type).and.peek(p)=='%') then
            if(section/=0.or.subscript==0.or.component/=0) then
                call error(p,'Derived array component assignment requires one scalar element');return
            end if
            p%p=p%p+1
            component=find_component(p,target_type,peek(p))
            if(p%diag%code/=0)return
            t=target_type-ty_derived_base
            target_type=p%prog%derived_types(t)%component_types(component)
            if(is_derived_type(target_type).and.p%prog%derived_types(t)%component_ranks(component)==0)then
                base=expr_t(kind=ex_element,typ=p%prog%symbols(s)%typ,symbol=s, &
                    real_kind=p%prog%symbols(s)%real_kind,line=line,column=col, &
                    left=subscript,right=second,third=third)
                j=add_expr(p,base)
                if(p%diag%code/=0)return
                call record_component_field_assignment(p,s,line,col,base_root=j)
                return
            end if
            p%p=p%p+1
            call check_module_write(p,s)
            if(p%diag%code/=0)return
        end if
        if(p%prog%symbols(s)%assumed_size.and.subscript==0)then
            if(section==0.or..not.legacy_assumed_section(p%prog,section,s))then
                call error(p,'Assumed-size array assignment requires a scalar subscript or a checked bounded rank-one section');return
            end if
        end if
        if(component>0.and.subscript==0.and.p%prog%symbols(s)%rank>0) then
            call error(p,'Derived array component assignment requires one scalar element');return
        end if
        if(component==0.and.is_derived_type(p%prog%symbols(s)%typ).and.p%prog%symbols(s)%rank/=0) then
            if(section/=0)then
                call error(p,'Derived array assignment requires an individual element component');return
            end if
            call expect(p,'=')
            p%record_gather_rhs=subscript==0.and.(valid_record_vector_out_dummy(p%prog,s).or. &
                valid_local_record_gather_destination(p%prog,s,p%scope))
            e=expression(p,0)
            p%record_gather_rhs=.false.
            if(p%diag%code/=0)return
            ins=instruction_t(op=op_assign,symbol=s,a=e,b=subscript,d=second,third=third, &
                line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
            if(subscript/=0)then
                if(valid_explicit_record_result_shape(p%prog,s,p%scope))then
                    if(.not.valid_explicit_record_result_element_assignment(p%prog,ins))then
                        call error(p,'Explicit-shape record RESULT element requires a bounded matching scalar record call, defined addition, or bare input dummy');return
                    end if
                else if(.not.valid_local_flat_record_element_assignment(p%prog,ins).and. &
                        .not.valid_intrinsic_owning_element_assignment(p%prog,ins).and. &
                        .not.valid_compound_owning_element_assignment(p%prog,ins).and. &
                        .not.valid_mixed_record_vector_element_assignment(p%prog,ins))then
                    call error(p,'Whole record element assignment requires a bounded local record vector and a supported matching scalar source');return
                end if
            else if(.not.valid_flat_record_result_assignment(p%prog,ins).and. &
                    .not.valid_flat_record_matrix_assignment(p%prog,ins).and. &
                    .not.valid_record_vector_assignment(p%prog,ins))then
                call error(p,'Derived array assignment requires a supported scalar field, direct record function result, or bounded OUT matrix copy');return
            end if
            call finish_line(p)
            if(p%diag%code==0)j=emit(p,ins)
            return
        end if
        is_complex_part=part_before_subscript.or.(target_type==ty_complex.and.peek(p)=='%')
        if(is_complex_part) then
            if(.not.part_before_subscript) p%p=p%p+1
            if(section/=0.or.component/=0) then
                call error(p,'Complex part assignment requires a variable or scalar element');return
            end if
            if(subscript==0) then
                call set_variable_expr(p,s,base)
                base%line=line;base%column=col
            else
                base=expr_t(kind=ex_element,typ=ty_complex,symbol=s, &
                    real_kind=p%prog%symbols(s)%real_kind,line=line,column=col, &
                    left=subscript,right=second,third=third)
            end if
            j=add_expr(p,base)
            if(p%diag%code/=0) return
            section=complex_part_suffix(p,j)
            if(p%diag%code/=0) return
            target_type=ty_real;subscript=0;second=0;third=0
            call check_module_write(p,s)
            if(p%diag%code/=0) return
        end if
        call expect(p,'=')
        if(p%diag%code/=0)return
        if(p%lexical_block==0.and.all([subscript,section,second,third,component]==0)) &
            p%integer_projection_parse=integer_projection_automatic_owner(p%prog,s,p%scope)>0
        e=expression(p,0)
        p%integer_projection_parse=.false.
        if(p%diag%code/=0) return
        if(peek(p)=='('.and.p%prog%expressions(e)%kind==ex_section.and.p%prog%expressions(e)%typ==ty_character)then
            j=character_array_substring_rhs(p,e)
            if(p%diag%code/=0)return
            e=j
            ins=instruction_t(op=op_assign,symbol=s,a=e,b=subscript,c=section,d=second,third=third, &
                line=line,column=col,scope=p%scope,lexical_block=p%lexical_block,component=component)
            if(.not.valid_character_array_substring_assignment(p%prog,ins))then
                call error(p,'Character array substring requires a whole private fixed-width rank-one assignment target');return
            end if
        end if
        if(type_has_record_array_components(p%prog,target_type-ty_derived_base))then
            call error(p,'Whole records with record-array components cannot be assigned');return
        end if
        if(type_has_nested_scalar_components(p%prog,target_type-ty_derived_base))then
            ins=instruction_t(op=op_assign,symbol=s,component=component,a=e,b=subscript,c=section,d=second,third=third, &
                line=line,column=col,scope=p%scope,lexical_block=p%lexical_block)
            if(.not.valid_nested_scalar_result_store(p%prog,ins))then
                call error(p,'Whole records with nested scalar components require a direct private scalar RESULT assignment');return
            end if
        end if
        call assignment_types(p,target_type,p%prog%expressions(e)%typ)
        if(p%prog%expressions(e)%rank>0) then
            target_rank=p%prog%symbols(s)%rank
            if(section/=0) target_rank=p%prog%expressions(section)%rank
            if(subscript/=0) target_rank=0
            if(target_rank/=p%prog%expressions(e)%rank) then
                call error(p,'Array assignment ranks do not conform')
            else if(is_complex_part) then
                associate(lhs=>p%prog%expressions(section),rhs=>p%prog%expressions(e))
                if(lhs%extent>=0.and.rhs%extent>=0.and.lhs%extent/=rhs%extent) then
                    call error(p,'Array assignment shapes do not conform')
                else if(target_rank>=2) then
                    if(any(lhs%dims>=0.and.rhs%dims>=0.and.lhs%dims/=rhs%dims)) &
                        call error(p,'Array assignment shapes do not conform')
                end if
                end associate
            else if(section==0.and..not.p%prog%symbols(s)%assumed_shape.and..not.p%prog%symbols(s)%is_automatic.and..not.p%prog%symbols(s)%is_allocatable.and..not.p%prog%symbols(s)%is_pointer) then
                dims=symbol_dims(p%prog%symbols(s))
                if(p%prog%expressions(e)%extent>=0) then
                    if(p%prog%expressions(e)%extent/=shape_size(dims)) &
                        call error(p,'Array assignment shapes do not conform')
                end if
                if(target_rank>=2) then
                    if(any(p%prog%expressions(e)%dims>=0.and.p%prog%expressions(e)%dims/=dims)) &
                        call error(p,'Array assignment shapes do not conform')
                end if
            end if
        end if
        call finish_line(p)
        ins%op=op_assign; ins%symbol=s; ins%a=e; ins%b=subscript; ins%c=section; ins%d=second; ins%line=line; ins%column=col
        ins%component=component; ins%third=third
        if(p%prog%symbols(s)%is_implicit_main_scalar)then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_default_main_scalar_write(p%prog,ins))then
                call error(p,'Default MAIN assignment requires a bare INTEGER target and scalar default INTEGER value');return
            end if
        end if
        if(valid_mixed_record_inout_dummy(p%prog,s).or.valid_local_fixed_mixed_record_vector(p%prog,s,p%scope))then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_mixed_record_inout_field_store(p%prog,ins))then
                call error(p,'Mixed record vector assignment requires an indexed scalar field and a bounded INTEGER selector');return
            end if
        end if
        if(valid_series_writable_view_local(p%prog,s,p%scope))then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_series_view_field_store(p%prog,ins))then
                call error(p,'Writable owning POINTER view assignment requires a primitive scalar field');return
            end if
        else if(valid_compound_owning_out_dummy(p%prog,s).or.valid_compound_series_out(p%prog,s))then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_compound_owning_element_assignment(p%prog,ins))then
                call error(p,'Compound owning OUT requires assignment from a matching private scalar to one cell');return
            end if
        else if(valid_intrinsic_owning_writable_dummy(p%prog,s).or.valid_series_explicit_out_dummy(p%prog,s))then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_intrinsic_owning_writable_field_store(p%prog,ins))then
                call error(p,'Owning record OUT/INOUT assignment requires an indexed primitive scalar field and bounded INTEGER selector');return
            end if
        end if
        if(valid_local_flat_record_matrix(p%prog,s,p%scope).or.valid_flat_record_matrix_writable_dummy(p%prog,s).or. &
           valid_flat_record_matrix_assumed_out_dummy(p%prog,s))then
            ins%scope=p%scope;ins%lexical_block=p%lexical_block
            if(.not.valid_flat_record_matrix_field_assignment(p%prog,ins))then
                call error(p,'Record matrix assignment requires a primitive scalar field selected by two scalar indices');return
            end if
        end if
        j=emit(p,ins)
    end subroutine
    subroutine add_default_main_assignment_scalar(p,s)
        type(parser_t),intent(inout)::p
        integer,intent(out)::s
        integer::j,token
        character(:),allocatable::name
        s=0
        if(p%scope/=0.or.p%lexical_block/=0.or..not.p%main_default_implicit)return
        token=p%p
        if(token<1.or.token>=p%n)return
        if(p%tokens(token)%kind/=tk_name.or.p%tokens(token+1)%kind/=tk_op.or.p%tokens(token+1)%text/='=')return
        name=p%tokens(token)%text
        if(len(name)<1.or.len(name)>63.or.reserved(name).or.name==trim(p%prog%name))return
        if(name(1:1)<'i'.or.name(1:1)>'n')return
        if(imported_name(p,name))return
        do j=1,p%prog%ns
            if(p%prog%symbols(j)%scope==0.and.p%prog%symbols(j)%lexical_block==0.and.p%prog%symbols(j)%name==name)return
        end do
        do j=1,p%prog%np
            if(p%prog%procedures(j)%module_id==0.and.p%prog%procedures(j)%name==name)return
        end do
        do j=1,p%prog%nu
            if(p%prog%use_scopes(j)/=0)cycle
            if(.not.p%prog%use_only(j))return
            if(any(p%prog%only_names(:p%prog%n_only(j),j)==name))return
        end do
        if(p%prog%ns>=max_symbols)then
            call error(p,'Symbol limit exceeded for default MAIN assignment');return
        end if
        p%prog%ns=p%prog%ns+1;s=p%prog%ns
        p%prog%symbols(s)=symbol_t(name=name,typ=ty_integer,line=p%tokens(token)%line, &
                                 column=p%tokens(token)%column,is_implicit_main_scalar=.true.)
    end subroutine
    subroutine record_component_field_assignment(p,s,line,col,base_root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s,line,col
        integer,intent(in),optional::base_root
        type(expr_t)::base
        type(instruction_t)::ins
        integer::owner,leaf,rhs,pc
        if(present(base_root))then
            owner=base_root
        else
            call set_variable_expr(p,s,base)
            base%line=line;base%column=col
            owner=add_expr(p,base)
            if(p%diag%code/=0)return
        end if
        leaf=derived_component_suffix(p,owner)
        if(p%diag%code/=0)return
        if(.not.valid_record_component_field(p%prog,leaf))then
            call error(p,'Record component assignment requires a single nested scalar field selector');return
        end if
        call expect(p,'=')
        rhs=expression(p,0)
        if(p%diag%code/=0)return
        call check_module_write(p,s)
        if(p%diag%code/=0)return
        ins=instruction_t(op=op_assign_record_component_field,symbol=s,a=rhs,b=leaf,line=line,column=col, &
            scope=p%scope,lexical_block=p%lexical_block)
        if(.not.valid_record_component_assignment(p%prog,ins))then
            call error(p,'Record component field assignment requires a writable owned record and compatible scalar value');return
        end if
        call finish_line(p)
        pc=emit(p,ins)
    end subroutine
    subroutine component_array_assignment(p,s,t,c,line,col)
        type(parser_t),intent(inout)::p
        integer,intent(in)::s,t,c,line,col
        type(instruction_t)::ins
        integer::rank,j,index1,index2,rhs,pc
        if(p%prog%symbols(s)%rank/=0.or.p%prog%symbols(s)%is_optional.or.p%prog%symbols(s)%is_pointer.or. &
           p%prog%symbols(s)%is_allocatable.or.p%prog%symbols(s)%scope/=p%scope)then
            call error(p,'Array component assignment requires an owned scalar record');return
        end if
        rank=p%prog%derived_types(t)%component_ranks(c);index1=0;index2=0
        if(take(p,'('))then
            index1=section_integer(p)
            if(rank==2)then
                call expect(p,',');index2=section_integer(p)
            end if
            call expect(p,')')
            rank=0
        end if
        call expect(p,'=');rhs=expression(p,0)
        if(p%diag%code/=0)return
        call assignment_types(p,p%prog%derived_types(t)%component_types(c),p%prog%expressions(rhs)%typ)
        if(p%prog%expressions(rhs)%rank/=0.and.p%prog%expressions(rhs)%rank/=rank)then
            call error(p,'Array component assignment rank mismatch');return
        end if
        call finish_line(p)
        ins=instruction_t(op=op_assign,symbol=s,component=c,a=rhs,b=index1,third=index2,line=line,column=col, &
                          scope=p%scope,lexical_block=p%lexical_block)
        if(is_derived_type(p%prog%derived_types(t)%component_types(c)))then
            if(.not.valid_flat_component_copy(p%prog,ins))then
                call error(p,'Record component copy needs a whole matching rank-one INTENT(IN) record array')
                return
            end if
        end if
        pc=emit(p,ins)
    end subroutine
    subroutine check_default_record_outputs(p,ins,allow_static_record)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        logical,intent(in),optional::allow_static_record
        logical::static_ok
        if(p%diag%code/=0)return
        ins%scope=p%scope;ins%lexical_block=p%lexical_block
        static_ok=.false.
        if(present(allow_static_record))static_ok=allow_static_record
        if(.not.static_ok.and.has_static_formatted_record_items(p%prog,ins))then
            call error(p,'Default formatted record transfer requires WRITE to * without extra controls');return
        end if
        if(.not.valid_record_output_items(p%prog,ins)) &
            call error(p,'Derived output requires a defined WRITE binding or a supported default record transfer')
    end subroutine
    subroutine print_statement(p)
        type(parser_t),intent(inout)::p
        integer::e,j
        logical::has_format
        type(instruction_t)::ins
        ins%op=op_print; ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
        allocate(ins%items(0))
        p%p=p%p+1
        call output_format(p,ins,has_format)
        if(.not.has_format) call expect(p,'*')
        ! An empty PRINT * is standard and emits an empty record.
        if(take(p,',')) then
            do while(p%diag%code==0)
                e=output_item(p,1)
                if(p%diag%code/=0) return
                ins%items=[ins%items,e]
                if(size(ins%items)>64) then
                    call error(p,'PRINT item limit exceeded'); return
                end if
                if(.not.take(p,',')) exit
            end do
        end if
        call finish_line(p)
        call check_default_record_outputs(p,ins)
        if(allocated(ins%format).and.p%diag%code==0) call validate_output_format(p,ins)
        j=emit(p,ins)
    end subroutine
    subroutine output_format(p,ins,found,dynamic_internal)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(inout)::ins
        logical,intent(out)::found
        logical,intent(in),optional::dynamic_internal
        integer::s,e,start
        if(present(dynamic_internal))then
            if(dynamic_internal)then
                start=p%p
                call constant_output_format(p,ins%format,found)
                if(p%diag%code/=0)return
                if(found)then
                    if(peek(p)==')'.or.peek(p)==',')return
                    deallocate(ins%format);p%p=start
                end if
                e=expression(p,0)
                if(p%diag%code/=0)return
                if(.not.valid_internal_format(p%prog,e,p%scope))then
                    call error(p,'Internal WRITE dynamic format requires bounded scalar CHARACTER names, literals, concatenation or TRIM')
                    return
                end if
                ins%format_expr=e;found=.true.;return
            end if
        end if
        call constant_output_format(p,ins%format,found)
        if(found.or.p%diag%code/=0) return
        if(p%tokens(p%p)%kind/=tk_name) return
        s=find_symbol(p,peek(p))
        if(s==0) return
        if(p%prog%symbols(s)%typ/=ty_character.or.p%prog%symbols(s)%rank/=0.or. &
           p%prog%symbols(s)%is_parameter) return
        ! PRIMARY may parse a subobject/call, but the bounded format contract
        ! accepts only the whole scalar data object and independently binds it.
        e=primary(p)
        if(p%diag%code/=0) return
        if(p%prog%expressions(e)%kind/=ex_variable.or.p%prog%expressions(e)%symbol/=s) then
            call error(p,'Runtime format requires a whole scalar CHARACTER variable');return
        end if
        ins%format_expr=e;found=.true.
    end subroutine
    subroutine constant_output_format(p,fmt,found)
        type(parser_t),intent(inout)::p
        character(:),allocatable,intent(out)::fmt
        logical,intent(out)::found
        integer::s
        found=.false.
        if(p%tokens(p%p)%kind==tk_string) then
            fmt=peek(p)
        else if(p%tokens(p%p)%kind==tk_name) then
            s=find_symbol(p,peek(p))
            if(s==0) return
            associate(v=>p%prog%symbols(s))
            if(.not.v%is_parameter.or..not.v%parameter_ready.or.v%typ/=ty_character.or.v%rank/=0) return
            if(v%constant_value%tag/=ty_character.or..not.allocated(v%constant_value%s)) return
            ! PARAMETER initialization has already applied the declared length.
            ! Freeze only the named scalar value, never an executable format.
            fmt=v%constant_value%s
            end associate
        else
            return
        end if
        p%p=p%p+1;found=.true.
    end subroutine
    subroutine validate_output_format(p,ins)
        type(parser_t),intent(inout)::p
        type(instruction_t),intent(in)::ins
        integer::types(16*size(ins%items)),j,e,w,n,t
        integer(int64)::counts(16*size(ins%items))
        logical::flat_record
        n=0;flat_record=.false.
        do j=1,size(ins%items)
            e=ins%items(j)
            w=formatted_record_gather_width(p%prog,ins,e)
            if(w>0)then
                n=n+1;types(n)=ty_integer
                counts(n)=w*p%prog%expressions(p%prog%expressions(e)%left)%extent
                flat_record=.true.;cycle
            end if
            w=formatted_record_vector_width(p%prog,ins,e)
            if(w>0)then
                n=n+1;types(n)=ty_integer;counts(n)=-1_int64;flat_record=.true.
                cycle
            end if
            w=static_formatted_record_width(p%prog,ins,e)
            if(w==0)w=nested_formatted_record_width(p%prog,ins,e)
            if(w>0)then
                t=p%prog%expressions(e)%typ-ty_derived_base
                types(n+1:n+w)=p%prog%derived_types(t)%component_types(:w)
                counts(n+1:n+w)=1_int64;n=n+w;flat_record=.true.
                cycle
            end if
            n=n+1;types(n)=p%prog%expressions(e)%typ;counts(n)=1_int64
            if(p%prog%expressions(e)%rank>0) counts(n)=p%prog%expressions(e)%extent
            if(p%prog%expressions(e)%kind==ex_output_do) counts(n)=-1_int64
        end do
        call validate_print_format(ins%format,types(:n),p%diag,ins%line,ins%column,counts(:n), &
            ins%op==op_print.or.ins%op==op_write_external,allow_empty=allows_empty_stdout_format(ins), &
            allow_external_fixed_f=fixed_external_format_unit(p%prog,ins),allow_dt=.not.flat_record)
    end subroutine
    recursive subroutine select_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::entry,arm,previous,j,a,b,k,t,nj,ios,nb,prior_cache_bytes,endpoint_bytes
        integer,allocatable::jumps(:),bounds(:)
        type(value_t)::lower,upper
        type(value_t),allocatable::values(:)
        logical::default_seen,is_range
        call enter_block(p)
        if(p%diag%code/=0) return
        ins%op=op_select;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        call expect(p,'select');call expect(p,'case');call expect(p,'(')
        ins%a=expression(p,0);call expect(p,')');call finish_line(p)
        if(p%diag%code/=0) return
        t=p%prog%expressions(ins%a)%typ
        if(p%prog%expressions(ins%a)%rank/=0.or.(t/=ty_integer.and.t/=ty_character.and.t/=ty_logical)) then
            call error(p,'SELECT CASE selector must be scalar INTEGER, CHARACTER or LOGICAL');return
        end if
        entry=emit(p,ins);previous=0;default_seen=.false.
        prior_cache_bytes=p%case_cache_bytes
        p%select_depth=p%select_depth+1
        ! One cached comparison value per endpoint; DEFAULT uses only an arm.
        allocate(jumps(max_source_case_alternatives+1),bounds(2*max_source_case_alternatives), &
                 values(2*max_source_case_alternatives),stat=ios)
        if(ios/=0)then
            call error(p,'Unable to allocate SELECT jump scratch');return
        end if
        nj=0;nb=0
        do while(peek(p)=='case'.and.p%diag%code==0)
            ins=instruction_t();ins%op=op_case;ins%a=entry
            ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
            allocate(ins%items(0));p%p=p%p+1
            if(take(p,'default')) then
                if(default_seen) call error(p,'Duplicate CASE DEFAULT')
                default_seen=.true.
            else
                call expect(p,'(')
                do while(p%diag%code==0)
                    if(nb==size(bounds)) then
                        call error(p,source_case_limit_message);return
                    end if
                    a=0;b=0;lower=value_t();upper=value_t()
                    if(peek(p)/=':') a=case_bound(p,t,lower)
                    is_range=take(p,':')
                    if(is_range) then
                        if(peek(p)/=')'.and.peek(p)/=',') b=case_bound(p,t,upper)
                        if(t==ty_logical) call error(p,'LOGICAL CASE ranges are invalid')
                        if(a==0.and.b==0) call error(p,'CASE range requires a bound')
                    else
                        b=a;upper=lower
                    end if
                    if(p%diag%code/=0) return
                    do k=1,nb,2
                        if(case_overlap(a,b,bounds(k),bounds(k+1),lower,upper,values(k),values(k+1))) then
                            call error(p,'Overlapping CASE selector values');return
                        end if
                    end do
                    endpoint_bytes=0
                    if(allocated(lower%s))endpoint_bytes=len(lower%s)
                    if(allocated(upper%s))endpoint_bytes=endpoint_bytes+len(upper%s)
                    if(endpoint_bytes>max_case_cache_bytes-p%case_cache_bytes)then
                        call error(p,'SELECT CASE CHARACTER cache byte limit exceeded (16777216)');return
                    end if
                    p%case_cache_bytes=p%case_cache_bytes+endpoint_bytes
                    bounds(nb+1:nb+2)=[a,b]
                    values(nb+1)=lower;values(nb+2)=upper;nb=nb+2
                    ins%items=[ins%items,a,b]
                    if(.not.take(p,',')) exit
                end do
                call expect(p,')')
            end if
            call finish_line(p)
            arm=emit(p,ins)
            if(p%diag%code/=0) return
            if(previous/=0) p%prog%code(previous)%target=arm
            previous=arm
            call statements(p)
            ins=instruction_t();ins%op=op_jump;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
            j=emit(p,ins)
            if(p%diag%code/=0)return
            if(nj>=size(jumps))then
                call error(p,'CASE arm limit exceeded (129)');return
            end if
            nj=nj+1;jumps(nj)=j
        end do
        call expect(p,'end');call expect(p,'select');call finish_line(p)
        if(p%diag%code/=0) return
        p%prog%code(entry)%target=p%prog%nc+1
        if(previous/=0) p%prog%code(previous)%target=p%prog%nc+1
        do k=1,nj
            p%prog%code(jumps(k))%target=p%prog%nc+1
        end do
        p%case_cache_bytes=prior_cache_bytes
        p%select_depth=p%select_depth-1
        p%block_depth=p%block_depth-1
    end subroutine
    subroutine prepare_main_character_data(p,first,last)
        type(parser_t),intent(inout)::p
        integer,intent(in)::first,last
        integer::i,s,n,j,root,pc,items(64),saved,counted
        type(expr_t)::e
        type(instruction_t)::ins
        character(63)::name
        counted=0;saved=p%p;i=first
        do while(i<last.and.p%diag%code==0)
            p%p=i
            if(peek(p)=='data'.and.p%tokens(i+1)%kind==tk_name)then
                counted=counted+1
                if(counted>64)then
                    call error(p,'MAIN CHARACTER DATA statement limit exceeded (64)');return
                end if
                ins=instruction_t(op=op_main_char_data,line=p%tokens(i)%line,column=p%tokens(i)%column)
                p%p=i+1
                call read_name(p,name)
                s=find_symbol(p,trim(name))
                if(p%diag%code/=0)return
                if(s<1.or.s>p%prog%ns)then
                    call error(p,'MAIN CHARACTER DATA requires an already declared object');return
                end if
                ins%symbol=s
                do j=p%prog%entry_pc,p%prog%nc
                    if(p%prog%code(j)%op==op_main_char_data.and.p%prog%code(j)%symbol==s)then
                        call error(p,'Duplicate MAIN CHARACTER DATA initialization');return
                    end if
                end do
                call expect(p,'/');n=0
                do while(p%diag%code==0)
                    if(p%tokens(p%p)%kind/=tk_string.or.n==size(items))then
                        call error(p,'MAIN CHARACTER DATA requires one list of 1:64 quoted literals');return
                    end if
                    e=expr_t(kind=ex_literal,typ=ty_character,line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    e%value=value_t(tag=ty_character,s=p%tokens(p%p)%text)
                    e%character_len=len(e%value%s)
                    root=add_expr(p,e)
                    if(p%diag%code/=0)return
                    n=n+1;items(n)=root
                    p%p=p%p+1
                    if(.not.take(p,','))exit
                end do
                call expect(p,'/');call finish_line(p)
                if(p%diag%code/=0)return
                ins%items=items(:n)
                if(.not.valid_main_character_data(p%prog,ins))then
                    call fail(p%diag,'MAIN CHARACTER DATA requires a single private fixed CHARACTER vector and matching literal count', &
                              ins%line,ins%column)
                    return
                end if
                pc=emit(p,ins)
                i=p%p
            else
                do while(i<last.and.p%tokens(i)%kind/=tk_eol)
                    i=i+1
                end do
                i=i+1
            end if
        end do
        p%p=saved
    end subroutine

    integer function case_bound(p,typ,value) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::typ
        type(value_t),intent(out)::value
        root=expression(p,0)
        if(p%diag%code/=0) return
        if(p%prog%expressions(root)%rank/=0.or.p%prog%expressions(root)%typ/=typ) then
            call error(p,'CASE bound must be scalar and match the selector type');return
        end if
        call require_constant(p,root,'CASE bounds must be constant expressions')
        if(p%diag%code==0) call evaluate_constant(p%prog,root,value,p%diag)
        if(p%diag%code/=0) then
            p%diag%code=1;p%diag%message="Invalid CASE bound: "//p%diag%message
        end if
    end function
    logical function case_overlap(a,b,c,d,lo1,hi1,lo2,hi2) result(overlap)
        integer,intent(in)::a,b,c,d
        type(value_t),intent(in)::lo1,hi1,lo2,hi2
        overlap=.false.
        if(a/=0.and.b/=0) then
            if(case_less(hi1,lo1)) return
        end if
        if(c/=0.and.d/=0) then
            if(case_less(hi2,lo2)) return
        end if
        if(b/=0.and.c/=0) then
            if(case_less(hi1,lo2)) return
        end if
        if(d/=0.and.a/=0) then
            if(case_less(hi2,lo1)) return
        end if
        overlap=.true.
    end function
    logical function case_less(a,b) result(less)
        type(value_t),intent(in)::a,b
        less=.false.
        select case(a%tag)
        case(ty_integer);less=a%i<b%i
        case(ty_character);less=a%s<b%s
        case(ty_logical);less=.not.a%l.and.b%l
        end select
    end function
    recursive subroutine if_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::cond,branch,nj,j,ios,existing
        integer,allocatable::jumps(:),grown(:)
        logical::elseif_arm
        call enter_block(p)
        if(p%diag%code/=0) return
        nj=0
        do
            ins=instruction_t()
            ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
            p%p=p%p+1;call expect(p,'(')
            cond=expression(p,0);call expect(p,')')
            if(p%diag%code/=0) return
            if(p%prog%expressions(cond)%typ/=ty_logical.or.p%prog%expressions(cond)%rank/=0) then
                call error(p,'IF condition must be scalar LOGICAL');return
            end if
            ins%op=op_branch;ins%a=cond;branch=emit(p,ins)
            if(p%diag%code/=0) return
            if(.not.take(p,'then')) then
                if(nj>0.or.peek(p)=='if'.or.peek(p)=='do'.or.peek(p)=='select'.or.peek(p)=='block'.or.peek(p)=='associate'.or. &
                   p%tokens(p%p+1)%text==':') then
                    call error(p,'Single-line IF requires a supported action statement');return
                end if
                if(peek(p)=='forall') then
                    call forall_statement(p,.true.)
                else if(peek(p)=='where') then
                    call where_statement(p,.true.)
                else
                    call statement(p)
                end if
                p%prog%code(branch)%target=p%prog%nc+1
                p%block_depth=p%block_depth-1;return
            end if
            call finish_line(p);call statements(p)
            if(p%diag%code/=0) return
            if(peek(p)/='else'.and.peek(p)/='elseif') then
                p%prog%code(branch)%target=p%prog%nc+1;exit
            end if
            ins%op=op_jump;ins%a=0
            j=emit(p,ins)
            if(p%diag%code/=0)return
            existing=0
            if(allocated(jumps))existing=size(jumps)
            if(nj==existing)then
                allocate(grown(min(max_instructions,max(8,2*existing))),stat=ios)
                if(ios/=0)then
                    call error(p,'Unable to allocate IF jump scratch');return
                end if
                if(existing>0)grown(:nj)=jumps(:nj)
                call move_alloc(grown,jumps)
            end if
            nj=nj+1;jumps(nj)=j
            p%prog%code(branch)%target=p%prog%nc+1
            elseif_arm=peek(p)=='elseif'
            if(.not.elseif_arm) then
                p%p=p%p+1
                elseif_arm=peek(p)=='if'
            end if
            if(elseif_arm) cycle
            call finish_line(p);call statements(p);exit
        end do
        if(.not.take(p,'endif')) then
            call expect(p,'end');call expect(p,'if')
        end if
        call finish_line(p)
        do j=1,nj
            p%prog%code(jumps(j))%target=p%prog%nc+1
        end do
        p%block_depth=p%block_depth-1
    end subroutine
    subroutine loop_transfer_statement(p)
        type(parser_t),intent(inout)::p
        type(instruction_t)::ins
        integer::depth,j,lex,b
        ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        ins%op=op_exit
        if(peek(p)=='cycle')ins%op=op_cycle
        p%p=p%p+1
        if(p%tokens(p%p)%kind==tk_name)call read_construct_name(p,ins%construct_name)
        call finish_line(p)
        if(p%diag%code/=0)return
        if(len_trim(ins%construct_name)==0)then
            do depth=p%block_depth,1,-1
                if(p%active_do_entry(depth)==0)cycle
                ins%a=p%active_do_entry(depth);j=emit(p,ins);return
            end do
        else
            lex=p%lexical_block
            do
                do depth=p%block_depth,1,-1
                    if(p%active_do_entry(depth)==0)cycle
                    if(p%prog%code(p%active_do_entry(depth))%lexical_block/=lex)cycle
                    if(ins%construct_name/=p%active_do_name(depth))cycle
                    ins%a=p%active_do_entry(depth);j=emit(p,ins);return
                end do
                b=p%lexical_block
                do while(b>0)
                    if(p%prog%blocks(b)%parent==lex.and.p%prog%blocks(b)%name==ins%construct_name)then
                        if(ins%op==op_cycle)then
                            call error(p,'CYCLE target must be a DO construct, not BLOCK');return
                        end if
                        ins%d=1;ins%a=p%prog%blocks(b)%first;j=emit(p,ins);return
                    end if
                    b=p%prog%blocks(b)%parent
                end do
                if(lex==0)exit
                lex=p%prog%blocks(lex)%parent
            end do
        end if
        if(ins%op==op_cycle.or.len_trim(ins%construct_name)==0)then
            call error(p,'EXIT/CYCLE requires a matching enclosing DO construct')
        else
            call error(p,'EXIT requires a matching enclosing DO or BLOCK construct')
        end if
    end subroutine
    subroutine where_statement(p,action_only)
        type(parser_t),intent(inout)::p
        logical,optional,intent(in)::action_only
        type(instruction_t)::ins
        integer::entry,arm,j,k,s,mask,rank,first_expr
        integer(int64)::dims(3)
        logical::inline,final_else,split_else
        first_expr=p%prog%ne+1
        ins%op=op_where;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        call expect(p,'where');call expect(p,'(')
        mask=expression(p,0);call expect(p,')')
        if(p%diag%code/=0) return
        if(p%prog%expressions(mask)%typ/=ty_logical.or.p%prog%expressions(mask)%rank<1.or.p%prog%expressions(mask)%rank>2) then
            call error(p,'WHERE mask must be a LOGICAL array');return
        end if
        ins%a=mask;inline=p%tokens(p%p)%kind/=tk_eol;ins%c=merge(1,0,inline)
        if(present(action_only)) then
            if(action_only.and..not.inline) then
                call error(p,'Single-line IF requires a WHERE statement, not a construct');return
            end if
        end if
        if(.not.inline) call finish_line(p)
        entry=emit(p,ins);arm=entry;final_else=.false.
        do while(p%diag%code==0)
            if(.not.inline) then
                if(peek(p)=='end'.or.peek(p)=='endwhere') exit
                split_else=.false.
                if(peek(p)=='else'.and.p%p<size(p%tokens))then
                    split_else=p%tokens(p%p+1)%kind==tk_name.and.p%tokens(p%p+1)%text=='where'
                end if
                if(peek(p)=='elsewhere'.or.split_else) then
                    if(final_else) then
                        call error(p,'ELSEWHERE without a mask must be last');return
                    end if
                    ins=instruction_t();ins%op=op_elsewhere;ins%d=entry
                    ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column;p%p=p%p+merge(2,1,split_else)
                    if(take(p,'(')) then
                        ins%a=expression(p,0);call expect(p,')')
                        if(p%diag%code/=0) return
                        if(p%prog%expressions(ins%a)%typ/=ty_logical.or. &
                           p%prog%expressions(ins%a)%rank/=p%prog%expressions(mask)%rank) then
                            call error(p,'ELSEWHERE mask must conform to the WHERE LOGICAL array');return
                        end if
                        if(p%prog%expressions(ins%a)%extent>=0.and.p%prog%expressions(mask)%extent>=0) then
                            if(p%prog%expressions(ins%a)%extent/=p%prog%expressions(mask)%extent.or. &
                               any(p%prog%expressions(ins%a)%dims/=p%prog%expressions(mask)%dims)) then
                                call error(p,'ELSEWHERE mask shape differs from WHERE');return
                            end if
                        end if
                    else
                        final_else=.true.
                    end if
                    call finish_line(p);j=emit(p,ins);p%prog%code(arm)%b=j;arm=j
                    cycle
                end if
            end if
            if(p%tokens(p%p)%kind/=tk_name.or.find_symbol(p,peek(p))==0) then
                call error(p,'WHERE body supports array assignments only; nested constructs are unsupported');return
            end if
            if(inline)p%where_assignment_mask=mask
            call assignment(p)
            p%where_assignment_mask=0
            if(p%diag%code/=0) return
            j=p%prog%nc;s=p%prog%code(j)%symbol;rank=p%prog%symbols(s)%rank
            if(p%prog%code(j)%c/=0) rank=p%prog%expressions(p%prog%code(j)%c)%rank
            if(rank<1.or.rank/=p%prog%expressions(mask)%rank.or. &
               p%prog%code(j)%b/=0.or.p%prog%code(j)%component/=0) then
                call error(p,'WHERE target must be a conforming whole array or section');return
            end if
            if(p%prog%code(j)%c==0.and..not.p%prog%symbols(s)%assumed_shape.and. &
               .not.p%prog%symbols(s)%is_automatic.and..not.p%prog%symbols(s)%is_allocatable.and..not.p%prog%symbols(s)%is_pointer) then
                dims=symbol_dims(p%prog%symbols(s))
                if(p%prog%expressions(mask)%extent>=0) then
                    if(product(dims)/=p%prog%expressions(mask)%extent.or. &
                       (rank==2.and.any(dims/=p%prog%expressions(mask)%dims))) then
                        call error(p,'WHERE target shape differs from mask');return
                    end if
                end if
            end if
            if(inline) exit
        end do
        if(.not.inline) then
            if(.not.take(p,'endwhere')) then
                call expect(p,'end');call expect(p,'where')
            end if
            call finish_line(p)
        end if
        if(p%diag%code/=0) return
        p%prog%code(arm)%b=p%prog%nc+1
        j=entry
        do while(j<=p%prog%nc)
            p%prog%code(j)%target=p%prog%nc+1;j=p%prog%code(j)%b
        end do
        do j=first_expr,p%prog%ne
            if(p%prog%expressions(j)%kind==ex_gather_rows) then
                if(valid_where_vector_gather(p%prog,j))then
                    if(any(p%prog%code(entry:p%prog%nc)%op==op_assign.and.p%prog%code(entry:p%prog%nc)%a==j))cycle
                end if
                call error(p,'WHERE gather requires a direct rank-one numeric RHS with private backing');return
            end if
            if(p%prog%expressions(j)%kind/=ex_user_call) cycle
            k=p%prog%expressions(j)%symbol
            if(.not.p%prog%procedures(k)%is_pure) then
                if(p%prog%expressions(j)%rank==1)then
                    if(valid_typed_external_function_call(p%prog,p%prog%expressions(j)).or. &
                       valid_where_external_math(p%prog,p%prog%expressions(j)))cycle
                end if
                if(p%prog%expressions(j)%rank==2)then
                    if(valid_where_external_math(p%prog,p%prog%expressions(j)))cycle
                end if
                call error(p,'WHERE requires PURE or a checked numeric vector function');return
            end if
        end do
    end subroutine

    subroutine forall_statement(p,action_only)
        type(parser_t),intent(inout)::p
        logical,optional,intent(in)::action_only
        type(instruction_t)::ins
        integer::entry,s,a,b,c,j,k,n,first_expr,header_end
        integer::indices(max_forall_indices)
        logical::inline
        ins%op=op_forall;ins%line=p%tokens(p%p)%line;ins%column=p%tokens(p%p)%column
        first_expr=p%prog%ne+1;indices=0;n=0;allocate(ins%items(0))
        call expect(p,'forall');call expect(p,'(')
        do while(p%diag%code==0)
            if(n==max_forall_indices) then
                call error(p,'FORALL supports at most three index variables');return
            end if
            s=find_symbol(p,peek(p))
            if(s==0) then
                call error(p,'FORALL index requires a declared local INTEGER scalar');return
            end if
            if(p%prog%symbols(s)%typ/=ty_integer.or.p%prog%symbols(s)%rank/=0.or. &
               p%prog%symbols(s)%scope/=p%scope.or.p%prog%symbols(s)%is_dummy.or. &
               p%prog%symbols(s)%is_parameter.or.any(p%active_do==s)) then
                call error(p,'FORALL index requires a local non-dummy INTEGER variable outside active DO controls');return
            end if
            if(any(indices==s)) then
                call error(p,'Duplicate FORALL index variable');return
            end if
            n=n+1;indices(n)=s;p%p=p%p+1;call expect(p,'=')
            a=section_integer(p);call expect(p,':');b=section_integer(p);c=0
            if(take(p,':')) c=section_integer(p)
            if(p%diag%code/=0) return
            ins%items=[ins%items,s,a,b,c]
            if(.not.take(p,',')) exit
            if(p%tokens(p%p)%kind==tk_name.and.p%tokens(p%p+1)%text=='=') cycle
            header_end=p%prog%ne
            ins%a=expression(p,0)
            exit
        end do
        if(ins%a==0) header_end=p%prog%ne
        call expect(p,')')
        if(p%diag%code/=0) return
        if(ins%a/=0) then
            if(p%prog%expressions(ins%a)%typ/=ty_logical.or.p%prog%expressions(ins%a)%rank/=0) then
                call error(p,'FORALL mask must be scalar LOGICAL');return
            end if
        end if
        do j=first_expr,header_end
            if(p%prog%expressions(j)%kind/=ex_variable) cycle
            if(any(indices==p%prog%expressions(j)%symbol)) then
                call error(p,'FORALL bounds and strides cannot reference an index in the same header');return
            end if
        end do
        inline=p%tokens(p%p)%kind/=tk_eol
        if(present(action_only)) then
            if(action_only.and..not.inline) then
                call error(p,'Single-line IF requires a FORALL statement, not a construct');return
            end if
        end if
        if(.not.inline) call finish_line(p)
        entry=emit(p,ins)
        do while(p%diag%code==0)
            if(.not.inline) then
                if(peek(p)=='end'.or.peek(p)=='endforall') exit
            end if
            if(p%tokens(p%p)%kind/=tk_name.or.find_symbol(p,peek(p))==0) then
                call error(p,'FORALL body supports array assignments only; nested constructs are unsupported');return
            end if
            call assignment(p)
            if(p%diag%code/=0) return
            j=p%prog%nc;s=p%prog%code(j)%symbol
            if(p%prog%code(j)%op/=op_assign.or.p%prog%symbols(s)%rank==0.or. &
               p%prog%code(j)%component/=0.or. &
               (p%prog%code(j)%b==0.and.p%prog%code(j)%c==0)) then
                call error(p,'FORALL target must be an array element or section');return
            end if
            if(n==3.and..not.valid_three_index_forall_target(p%prog,p%prog%code(j)))then
                call error(p,'Three-index FORALL requires a rank-three element target');return
            end if
            if(inline) exit
        end do
        if(.not.inline) then
            if(.not.take(p,'endforall')) then
                call expect(p,'end');call expect(p,'forall')
            end if
            call finish_line(p)
        end if
        if(p%diag%code/=0) return
        p%prog%code(entry)%target=p%prog%nc+1
        do j=first_expr,p%prog%ne
            if(p%prog%expressions(j)%kind==ex_gather_rows) then
                call error(p,'Vector row gathering inside WHERE/FORALL is unsupported');return
            end if
            if(p%prog%expressions(j)%kind/=ex_user_call) cycle
            k=p%prog%expressions(j)%symbol
            if(.not.p%prog%procedures(k)%is_pure) then
                call error(p,'FORALL expressions may reference only PURE user functions');return
            end if
        end do
    end subroutine

    recursive subroutine associate_statement(p)
        type(parser_t),intent(inout)::p
        integer,parameter::max_assoc=8
        integer::b,parent,n,j,k,r,t,line,col,entry,ios
        integer::roots(max_assoc),symbols(max_assoc),lines(max_assoc),columns(max_assoc)
        character(63)::names(max_assoc)
        type(instruction_t)::ins
        call enter_block(p)
        if(p%diag%code/=0)return
        if(p%prog%nb==max_blocks)then
            call error(p,'BLOCK construct limit exceeded');return
        end if
        line=p%tokens(p%p)%line;col=p%tokens(p%p)%column
        parent=p%lexical_block;n=0
        call expect(p,'associate');call expect(p,'(')
        do
            if(p%diag%code/=0)return
            if(n==max_assoc)then
                call error(p,'ASSOCIATE selector count exceeds 8');return
            end if
            n=n+1
            lines(n)=p%tokens(p%p)%line;columns(n)=p%tokens(p%p)%column
            call read_construct_name(p,names(n))
            if(p%diag%code/=0)return
            if(any(names(:n-1)==names(n)))then
                call error(p,'Duplicate ASSOCIATE name');return
            end if
            call expect(p,'=>')
            r=expression(p,0)
            if(p%diag%code/=0)return
            if(associate_selector_mode(p%prog,r,p%scope,parent)==0)then
                call error(p,'Unsupported ASSOCIATE selector: use scalar expressions or fixed whole/full-section arrays');return
            end if
            roots(n)=r
            if(.not.take(p,','))exit
        end do
        call expect(p,')');call finish_line(p)
        if(p%diag%code/=0)return
        b=p%prog%nb+1;p%prog%nb=b
        p%prog%blocks(b)%parent=parent;p%prog%blocks(b)%scope=p%scope
        p%prog%blocks(b)%line=line;p%prog%blocks(b)%column=col
        if(n>max_symbols-p%prog%ns)then
            call error(p,'Symbol limit exceeded');return
        end if
        do k=1,n
            j=p%prog%ns+1;p%prog%ns=j;symbols(k)=j
            associate(e=>p%prog%expressions(roots(k)))
            p%prog%symbols(j)=symbol_t(name=names(k),typ=e%typ,rank=e%rank, &
                real_kind=e%real_kind,scope=p%scope,lexical_block=b, &
                line=lines(k),column=columns(k),is_associate=.true.)
            t=associate_selector_mode(p%prog,roots(k),p%scope,parent)
            if(t==2.or.t==4)then
                associate(v=>p%prog%symbols(e%symbol),alias=>p%prog%symbols(j))
                if(t==2)then
                    alias%lower_bound=v%lower_bound;alias%upper_bound=v%upper_bound
                    alias%lower_bound2=v%lower_bound2;alias%upper_bound2=v%upper_bound2
                else
                    alias%lower_bound=1;alias%upper_bound=max(0_int64,v%upper_bound-v%lower_bound+1)
                    if(v%rank==2)then
                        alias%lower_bound2=1;alias%upper_bound2=max(0_int64,v%upper_bound2-v%lower_bound2+1)
                    end if
                end if
                end associate
            end if
            end associate
        end do
        allocate(p%prog%blocks(b)%associate_selectors(n),p%prog%blocks(b)%associate_symbols(n),stat=ios)
        if(ios/=0)then
            call error(p,'Unable to allocate ASSOCIATE metadata');return
        end if
        p%prog%blocks(b)%associate_selectors=roots(:n);p%prog%blocks(b)%associate_symbols=symbols(:n)
        p%lexical_block=b
        ins=instruction_t(op=op_block_enter,a=b,line=line,column=col)
        entry=emit(p,ins);p%prog%blocks(b)%first=entry
        if(p%diag%code/=0)return
        call statements(p)
        if(p%diag%code/=0)return
        p%prog%blocks(b)%end_line=p%tokens(p%p)%line
        p%prog%blocks(b)%end_column=p%tokens(p%p)%column
        if(.not.take(p,'endassociate'))then
            call expect(p,'end');call expect(p,'associate')
        end if
        call finish_line(p)
        if(p%diag%code/=0)return
        ins=instruction_t(op=op_block_end,a=b,target=entry, &
            line=p%prog%blocks(b)%end_line,column=p%prog%blocks(b)%end_column)
        j=emit(p,ins);p%prog%blocks(b)%last=j;p%prog%code(entry)%target=j
        p%lexical_block=parent;p%block_depth=p%block_depth-1
    end subroutine

    recursive subroutine block_statement(p,construct_name)
        type(parser_t),intent(inout)::p
        character(*),optional,intent(in)::construct_name
        type(instruction_t)::ins
        integer::b,parent,typ,first_symbol,j,k,entry
        character(63)::end_name
        call enter_block(p)
        if(p%diag%code/=0)return
        if(p%prog%nb==max_blocks)then
            call error(p,'BLOCK construct limit exceeded');return
        end if
        parent=p%lexical_block
        p%prog%nb=p%prog%nb+1;b=p%prog%nb
        p%prog%blocks(b)%parent=parent;p%prog%blocks(b)%scope=p%scope
        p%prog%blocks(b)%line=p%tokens(p%p)%line
        p%prog%blocks(b)%column=p%tokens(p%p)%column
        if(present(construct_name))p%prog%blocks(b)%name=construct_name
        if(len_trim(p%prog%blocks(b)%name)>0)then
            do j=1,b-1
                if(p%prog%blocks(j)%scope/=p%scope.or.p%prog%blocks(j)%parent/=parent)cycle
                if(p%prog%blocks(j)%name==p%prog%blocks(b)%name)then
                    call error(p,'BLOCK construct names must be distinct within a scoping unit');return
                end if
            end do
            do j=1,p%named_do_count
                if(p%named_do_scope(j)/=p%scope.or.p%named_do_lexical(j)/=parent)cycle
                if(p%named_do_names(j)==p%prog%blocks(b)%name)then
                    call error(p,'BLOCK name conflicts with a DO construct');return
                end if
            end do
        end if
        p%lexical_block=b
        ins%op=op_block_enter;ins%a=b
        ins%line=p%prog%blocks(b)%line;ins%column=p%prog%blocks(b)%column
        ins%construct_name=p%prog%blocks(b)%name
        entry=emit(p,ins);p%prog%blocks(b)%first=entry
        call expect(p,'block');call finish_line(p)
        do while(p%diag%code==0)
            if(peek(p)=='use'.or.peek(p)=='implicit')then
                call error(p,'BLOCK USE and IMPLICIT statements are unsupported');return
            end if
            if(p%tokens(p%p+1)%text==':')exit
            typ=declaration_type(p);if(typ==0)exit
            first_symbol=p%prog%ns+1
            call declaration(p,typ)
            if(p%diag%code/=0)return
            do j=first_symbol,p%prog%ns
                associate(v=>p%prog%symbols(j))
                if(v%typ<ty_integer.or.v%typ>ty_character.or.v%rank>3.or. &
                   v%is_pointer.or.v%is_target.or.v%is_saved.or. &
                   v%is_automatic.or.v%is_dummy.or.v%is_optional.or.v%assumed_shape.or. &
                   (v%deferred_character.and..not.(v%typ==ty_character.and.v%is_allocatable)).or. &
                   (v%typ==ty_character.and.v%character_len<0.and..not.v%deferred_character))then
                    call error(p,'BLOCK locals require intrinsic fixed-shape non-SAVE data or PARAMETER');return
                end if
                if(v%is_allocatable)then
                    if(v%rank<1.or.v%rank>3)then
                        call error(p,'BLOCK ALLOCATABLE locals require intrinsic rank-one/two/three arrays');return
                    end if
                    if(v%typ==ty_character)then
                        if(v%real_kind/=4.or.v%character_len>65536.or. &
                           (v%deferred_character.and.(v%character_len/=-1.or.v%length_expr/=0)))then
                            call error(p,'BLOCK CHARACTER ALLOCATABLE requires fixed or deferred default-kind length');return
                        end if
                    end if
                end if
                if(v%initializer_expr/=0.and..not.v%is_parameter)then
                    call error(p,'Initialized BLOCK variables are unsupported');return
                end if
                end associate
            end do
            if(p%prog%nc/=entry)then
                call error(p,'Initialized BLOCK variables are unsupported');return
            end if
        end do
        call statements(p)
        if(p%diag%code/=0)return
        p%prog%blocks(b)%end_line=p%tokens(p%p)%line
        p%prog%blocks(b)%end_column=p%tokens(p%p)%column
        if(.not.take(p,'endblock'))then
            call expect(p,'end');call expect(p,'block')
        end if
        end_name=''
        if(p%tokens(p%p)%kind==tk_name)call read_construct_name(p,end_name)
        if(end_name/=p%prog%blocks(b)%name)then
            call error(p,'END BLOCK construct name does not match BLOCK');return
        end if
        call finish_line(p)
        if(p%diag%code/=0)return
        ins=instruction_t();ins%op=op_block_end;ins%a=b;ins%target=entry
        ins%line=p%prog%blocks(b)%end_line;ins%column=p%prog%blocks(b)%end_column
        ins%construct_name=p%prog%blocks(b)%name
        j=emit(p,ins);p%prog%blocks(b)%last=j;p%prog%code(entry)%target=j
        do k=entry+1,j-1
            if(p%prog%code(k)%op/=op_exit.or.p%prog%code(k)%d/=1)cycle
            if(p%prog%code(k)%a==entry)p%prog%code(k)%target=j
        end do
        p%lexical_block=parent;p%block_depth=p%block_depth-1
    end subroutine

    recursive subroutine do_statement(p,construct_name)
        type(parser_t),intent(inout)::p
        character(*),optional,intent(in)::construct_name
        type(instruction_t)::ins
        integer::s,a,b,c,entry,j,k
        character(63)::end_name
        call enter_block(p)
        if(p%diag%code/=0) return
        ins%line=p%tokens(p%p)%line; ins%column=p%tokens(p%p)%column
        if(present(construct_name)) ins%construct_name=construct_name
        if(len_trim(ins%construct_name)>0) then
            do k=1,p%prog%nb
                if(p%prog%blocks(k)%scope/=p%scope.or.p%prog%blocks(k)%parent/=p%lexical_block)cycle
                if(p%prog%blocks(k)%name==ins%construct_name)then
                    call error(p,'DO name conflicts with a BLOCK construct');return
                end if
            end do
            do k=1,p%named_do_count
                if(p%named_do_scope(k)/=p%scope.or.p%named_do_lexical(k)/=p%lexical_block) cycle
                if(p%named_do_names(k)==ins%construct_name) then
                    call error(p,'DO construct names must be distinct within a scoping unit');return
                end if
            end do
            if(p%named_do_count==max_instructions) then
                call error(p,'Named DO construct limit exceeded');return
            end if
            if(p%named_do_count==size(p%named_do_scope))then
                call grow_named_do(p)
                if(p%diag%code/=0)return
            end if
            p%named_do_count=p%named_do_count+1
            p%named_do_names(p%named_do_count)=ins%construct_name
            p%named_do_scope(p%named_do_count)=p%scope
            p%named_do_lexical(p%named_do_count)=p%lexical_block
        end if
        p%p=p%p+1
        s=0;a=0;b=0;c=0
        if(p%tokens(p%p)%kind==tk_eol) then
            ! No loop-control: the instruction budget bounds execution.
            ins%d=1
            call finish_line(p)
        else if(p%tokens(p%p)%kind==tk_name.and.peek(p)=='while'.and.p%tokens(p%p+1)%text/='=') then
            ins%d=2
            p%p=p%p+1
            call expect(p,'(');a=expression(p,0);call expect(p,')')
            if(p%diag%code/=0) return
            if(p%prog%expressions(a)%typ/=ty_logical.or.p%prog%expressions(a)%rank/=0) then
                call error(p,'DO WHILE condition must be scalar LOGICAL');return
            end if
            call finish_line(p)
        else
            s=find_symbol(p,peek(p),include_inactive_implicit_do=.true.)
            if(s==0.and.p%tokens(p%p+1)%kind==tk_op.and.p%tokens(p%p+1)%text=='=') &
                call add_implicit_procedure_scalar(p,p%p,s)
            if(s==0.and.p%diag%code==0)call add_default_main_do_index(p,s)
            if(s==0) then
                call error(p,'DO requires a declared INTEGER scalar'); return
            end if
            if(p%prog%symbols(s)%is_implicit_main_output_do)then
                call error(p,'An output-only implicit WRITE index requires an explicit declaration for counted DO');return
            end if
            if(p%prog%symbols(s)%typ/=ty_integer.or.p%prog%symbols(s)%rank/=0.or. &
               (p%prog%symbols(s)%real_kind/=4.and.p%prog%symbols(s)%real_kind/=8)) then
                call error(p,'DO variable must be an INTEGER scalar of kind 4 or 8'); return
            end if
            if(p%prog%symbols(s)%dummy_intent==1) then
                call error(p,'INTENT(IN) dummy cannot be a DO variable'); return
            end if
            if(p%prog%symbols(s)%is_parameter) then
                call error(p,'DO variable cannot be a PARAMETER constant'); return
            end if
            if(any(p%active_do==s)) then
                call error(p,'A nested DO cannot redefine an active DO variable'); return
            end if
            p%p=p%p+1; call expect(p,'=')
            a=expression(p,0); call expect(p,','); b=expression(p,0); c=0
            if(take(p,',')) c=expression(p,0)
            call finish_line(p)
            if(p%diag%code/=0) return
            if(p%prog%expressions(a)%typ/=ty_integer.or.p%prog%expressions(b)%typ/=ty_integer.or. &
               p%prog%expressions(a)%rank/=0.or.p%prog%expressions(b)%rank/=0) &
                call error(p,'DO bounds must be scalar INTEGER')
            if(c/=0) then
                if(p%prog%expressions(c)%typ/=ty_integer.or.p%prog%expressions(c)%rank/=0) &
                    call error(p,'DO step must be scalar INTEGER')
            end if
        end if
        ins%op=op_do; ins%symbol=s; ins%a=a; ins%b=b; ins%c=c; entry=emit(p,ins)
        if(p%diag%code/=0) return
        p%active_do(p%block_depth)=s
        p%active_do_entry(p%block_depth)=entry
        p%active_do_name(p%block_depth)=ins%construct_name
        call statements(p)
        if(.not.take(p,'enddo')) then
            call expect(p,'end');call expect(p,'do')
        end if
        end_name=''
        if(p%tokens(p%p)%kind==tk_name) call read_construct_name(p,end_name)
        if(end_name/=ins%construct_name) call error(p,'END DO construct name does not match DO')
        call finish_line(p)
        if(p%diag%code/=0) return
        ins%op=op_next; ins%a=entry; ins%b=0; ins%c=0; ins%target=entry+1
        j=emit(p,ins)
        p%prog%code(entry)%target=p%prog%nc+1
        do k=entry+1,j-1
            if(p%prog%code(k)%a/=entry) cycle
            if(p%prog%code(k)%op==op_exit) p%prog%code(k)%target=j+1
            if(p%prog%code(k)%op==op_cycle) p%prog%code(k)%target=j
        end do
        p%active_do(p%block_depth)=0
        p%active_do_entry(p%block_depth)=0
        p%active_do_name(p%block_depth)=''
        p%block_depth=p%block_depth-1
    end subroutine
    subroutine add_default_main_do_index(p,s,output_control)
        type(parser_t),intent(inout)::p
        integer,intent(out)::s
        integer,intent(in),optional::output_control
        integer::token
        character(:),allocatable::name
        s=0
        if(.not.p%main_default_implicit.or.p%scope/=0.or.p%lexical_block/=0)return
        token=p%p
        if(present(output_control))token=output_control
        if(token<1.or.token>=p%n)return
        if(p%tokens(token)%kind/=tk_name.or.p%tokens(token+1)%text/='=')return
        name=p%tokens(token)%text
        if(len(name)<1.or.len(name)>63.or.reserved(name))return
        if(iachar(name(1:1))<iachar('i').or.iachar(name(1:1))>iachar('n'))return
        if(p%prog%ns>=max_symbols)then
            call error(p,'Symbol limit exceeded for default INTEGER DO index');return
        end if
        p%prog%ns=p%prog%ns+1;s=p%prog%ns
        p%prog%symbols(s)=symbol_t(name=name,typ=ty_integer,line=p%tokens(token)%line, &
                                 column=p%tokens(token)%column,is_implicit_main_do=.true., &
                                 is_implicit_main_output_do=present(output_control))
    end subroutine
    subroutine enter_block(p)
        type(parser_t),intent(inout)::p
        if(p%block_depth==max_depth) then
            call error(p,'Block nesting limit exceeded'); return
        end if
        p%block_depth=p%block_depth+1
    end subroutine

    recursive integer function expression(p,minprec) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::minprec
        type(expr_t)::e
        integer::rhs,prec,nextprec,ltyp,rtyp,f
        character(:),allocatable::op
        logical::gather_saved
        root=0
        if(p%diag%code/=0) return
        p%depth=p%depth+1
        if(p%depth>max_depth) then
            call error(p,'Expression nesting limit exceeded'); p%depth=p%depth-1; return
        end if
        op=peek(p)
        if(p%tokens(p%p)%kind==tk_op.and.custom_operator(op)) then
            e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
            p%p=p%p+1
            ! A defined unary operator binds more tightly than exponentiation.
            rhs=primary(p)
            if(p%diag%code==0) then
                f=find_operator(p,op,[rhs])
                if(f==0) call error(p,'No matching accessible defined operator: '//op)
                if(p%diag%code==0) then
                    e%kind=ex_user_call;e%op=op;e%symbol=f;e%args=[rhs]
                    call user_call_type(p,e)
                    root=add_expr(p,e)
                end if
            end if
        else if(p%tokens(p%p)%kind==tk_op.and.(op=='+'.or.op=='-'.or.op=='.not.')) then
            if((op=='+'.or.op=='-').and.minprec>7) then
                call error(p,'Unary sign after an operator requires parentheses'); p%depth=p%depth-1; return
            end if
            if(op=='.not.'.and.minprec>4) then
                call error(p,'Misplaced logical negation'); p%depth=p%depth-1; return
            end if
            e%line=p%tokens(p%p)%line; e%column=p%tokens(p%p)%column
            p%p=p%p+1; nextprec=9
            if(op=='.not.') then
                nextprec=4
                if(p%tokens(p%p)%kind==tk_op.and.peek(p)=='.not.') then
                    call error(p,'Consecutive .NOT. operators require parentheses')
                    p%depth=p%depth-1; return
                end if
            end if
            rhs=expression(p,nextprec)
            if(p%diag%code==0) then
                e%op=op; e%typ=p%prog%expressions(rhs)%typ
                if((op=='+'.or.op=='-').and.is_derived_type(e%typ))then
                    f=find_operator(p,op,[rhs])
                    if(f==0)call error(p,'No matching accessible unary operator: '//op)
                    if(p%diag%code==0)then
                        e%kind=ex_user_call;e%symbol=f;e%args=[rhs]
                        call user_call_type(p,e)
                        if(p%diag%code==0)root=add_expr(p,e)
                    end if
                else
                    e%kind=ex_unary; e%left=rhs
                    e%real_kind=p%prog%expressions(rhs)%real_kind
                    call merge_shape(p,e,rhs)
                    if(op=='.not.') then
                        if(e%typ/=ty_logical) call error(p,'.NOT. requires LOGICAL operand')
                    else
                        if(.not.numeric(e%typ)) call error(p,'Unary sign requires numeric operand')
                    end if
                    root=add_expr(p,e)
                end if
            end if
        else
            root=primary(p)
        end if
        do while(p%diag%code==0)
            ! Quoted operator spellings are CHARACTER data, never syntax.
            if(p%tokens(p%p)%kind/=tk_op) exit
            op=peek(p)
            if(op=='/'.and.p%tokens(p%p+1)%text==')') exit
            prec=precedence(op)
            if(prec<minprec) exit
            e=expr_t(); e%line=p%tokens(p%p)%line; e%column=p%tokens(p%p)%column
            p%p=p%p+1; nextprec=prec+1
            if(op=='**') nextprec=prec
            gather_saved=p%record_gather_operator_rhs
            p%record_gather_operator_rhs=gather_saved.or.op=='.notin.'.or.op=='.in.'.or.canonical_record_relation(op)=='/='
            rhs=expression(p,nextprec)
            p%record_gather_operator_rhs=gather_saved
            if(p%diag%code/=0) exit
            e%kind=ex_binary; e%op=op; e%left=root; e%right=rhs
            ltyp=p%prog%expressions(root)%typ; rtyp=p%prog%expressions(rhs)%typ
            if(custom_operator(op).or.is_derived_type(ltyp).or.is_derived_type(rtyp).or. &
               (op=='+'.and.(ltyp==ty_character.or.rtyp==ty_character))) then
                f=find_operator(p,op,[root,rhs],e%bound_type,e%bound_binding)
                if(p%diag%code/=0) exit
                if(f==0) then
                    call error(p,'No matching accessible defined operator: '//op); exit
                end if
                e%kind=ex_user_call;e%symbol=f;e%args=[root,rhs]
                e%op=canonical_record_relation(op)
                call user_call_type(p,e)
                root=add_expr(p,e);cycle
            end if
            call merge_shape(p,e,root)
            call merge_shape(p,e,rhs)
            select case(prec)
            case(7,8,10)
                if(.not.numeric(ltyp).or..not.numeric(rtyp)) call error(p,'Arithmetic requires numeric operands')
                e%typ=ty_integer
                if(ltyp==ty_real.or.rtyp==ty_real) e%typ=ty_real
                if(ltyp==ty_complex.or.rtyp==ty_complex) e%typ=ty_complex
                if(e%typ==ty_complex) then
                    if(ltyp==ty_complex.or.ltyp==ty_real) e%real_kind=p%prog%expressions(root)%real_kind
                    if(rtyp==ty_complex.or.rtyp==ty_real) e%real_kind=max(e%real_kind,p%prog%expressions(rhs)%real_kind)
                end if
                if(ltyp==e%typ.and.e%typ/=ty_complex) e%real_kind=p%prog%expressions(root)%real_kind
                if(rtyp==e%typ) e%real_kind=max(e%real_kind,p%prog%expressions(rhs)%real_kind)
            case(6)
                if(ltyp/=ty_character.or.rtyp/=ty_character) &
                    call error(p,'Concatenation requires CHARACTER operands')
                e%typ=ty_character
                if(p%prog%expressions(root)%character_len>=0.and.p%prog%expressions(rhs)%character_len>=0) then
                    e%character_len=p%prog%expressions(root)%character_len+p%prog%expressions(rhs)%character_len
                    if(e%character_len>65536) call error(p,'CHARACTER concatenation length limit exceeded (65536)')
                end if
            case(5)
                if((.not.numeric(ltyp).or..not.numeric(rtyp)).and. &
                   .not.(ltyp==ty_character.and.rtyp==ty_character)) &
                    call error(p,'Comparison requires numeric operands or CHARACTER operands')
                if(ltyp==ty_complex.or.rtyp==ty_complex) then
                    if(op/='=='.and.op/='/='.and.op/='.eq.'.and.op/='.ne.') &
                        call error(p,'Ordered comparisons do not accept COMPLEX operands')
                end if
                e%typ=ty_logical
            case default
                if(ltyp/=ty_logical.or.rtyp/=ty_logical) call error(p,'Logical operator requires LOGICAL operands')
                e%typ=ty_logical
            end select
            root=add_expr(p,e)
        end do
        p%depth=p%depth-1
    end function
    integer function precedence(op) result(p)
        character(*),intent(in)::op
        p=-1
        if(custom_operator(op)) p=0
        select case(op)
        case('.eqv.','.neqv.'); p=1
        case('.or.'); p=2
        case('.and.'); p=3
        case('==','/=','<','<=','>','>=','.eq.','.ne.','.lt.','.le.','.gt.','.ge.'); p=5
        case('//'); p=6
        case('+','-'); p=7
        case('*','/'); p=8
        case('**'); p=10
        end select
    end function
    logical function custom_operator(op) result(custom)
        character(*),intent(in)::op
        integer::j,n
        n=len_trim(op);custom=.false.
        ! The retained producer operator stack has 16-character storage.
        if(n<3.or.n>16) return
        if(op(1:1)/='.'.or.op(n:n)/='.') return
        do j=2,n-1
            if(.not.letter(op(j:j))) return
        end do
        select case(op)
        case('.true.','.false.','.and.','.or.','.not.','.eqv.','.neqv.', &
             '.eq.','.ne.','.lt.','.le.','.gt.','.ge.')
            return
        end select
        custom=.true.
    end function
    subroutine boz_int_arguments(p,e,handled)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        logical,intent(out)::handled
        integer::scan,level,j,slot,kind_root,n
        logical::seen_keyword,seen(2)
        character(:),allocatable::keyword,raw
        type(value_t)::kind_value
        handled=.false.;level=0
        ! Look only for a top-level prefix literal in this INT actual list.
        do scan=p%p,p%n-1
            if(p%tokens(scan)%text=='('.or.p%tokens(scan)%text=='[')level=level+1
            if(p%tokens(scan)%text==')')then
                if(level==0)exit
                level=level-1
            end if
            if(p%tokens(scan)%text==']')level=level-1
            if(level==0.and.p%tokens(scan)%kind==tk_name.and.p%tokens(scan+1)%kind==tk_string)then
                handled=.true.;exit
            end if
        end do
        if(.not.handled)return
        seen=.false.;seen_keyword=.false.;kind_root=0;n=0
        do
            n=n+1;slot=n;keyword=''
            if(p%tokens(p%p+1)%text=='=')then
                keyword=peek(p);p%p=p%p+2;seen_keyword=.true.
                select case(keyword)
                case('a');slot=1
                case('kind');slot=2
                case default
                    call error(p,'INT BOZ accepts only A and KIND');return
                end select
            else if(seen_keyword)then
                call error(p,'Positional INT argument follows keyword');return
            end if
            if(slot<1.or.slot>2)then
                call error(p,'INT BOZ argument count differs');return
            end if
            if(seen(slot))then
                call error(p,'Repeated INT BOZ argument');return
            end if
            seen(slot)=.true.
            if(slot==1)then
                if(p%tokens(p%p)%kind/=tk_name.or.p%tokens(p%p+1)%kind/=tk_string)then
                    call error(p,'INT BOZ A must be a bare prefix B/O/Z literal');return
                end if
                if(p%tokens(p%p+1)%character_continued)then
                    call error(p,'Continued BOZ literals are unsupported');return
                end if
                if(.not.allocated(p%tokens(p%p+1)%raw))then
                    call error(p,'Missing BOZ source spelling');return
                end if
                raw=peek(p)//p%tokens(p%p+1)%raw;p%p=p%p+2
            else
                kind_root=expression(p,0)
                if(p%diag%code/=0)return
                if(.not.valid_boz_kind_selector(p%prog,kind_root))then
                    call error(p,'Unsupported or over-budget BOZ INT KIND selector');return
                end if
                call require_constant(p,kind_root,'INT BOZ KIND must be constant')
                if(p%diag%code/=0)return
                call evaluate_constant(p%prog,kind_root,kind_value,p%diag)
                if(p%diag%code/=0)return
                if(kind_value%tag/=ty_integer.or.(kind_value%i/=4.and.kind_value%i/=8))then
                    call error(p,'INT BOZ supports KIND4/8');return
                end if
            end if
            if(.not.take(p,','))exit
        end do
        call expect(p,')')
        if(p%diag%code/=0)return
        if(.not.seen(1))then
            call error(p,'INT BOZ requires A');return
        end if
        e%kind=ex_boz_int;e%typ=ty_integer;e%real_kind=4;e%op='int'
        allocate(e%args(0))
        if(kind_root/=0)then
            e%real_kind=int(kind_value%i);e%args=[kind_root];e%intrinsic_mask=2
        end if
        e%value=value_t(tag=ty_integer,real_kind=e%real_kind,s=raw)
        if(.not.decode_boz_int(raw,e%real_kind,e%value%i)) &
            call error(p,'Invalid B/O/Z prefix literal or more than64 significant bits')
    end subroutine
    recursive logical function complex_literal_part(p,a) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::a
        integer::v
        ok=.false.
        if(a<1.or.a>p%prog%ne)return
        associate(e=>p%prog%expressions(a))
        if(e%rank/=0.or.e%parenthesized.or.(e%typ/=ty_integer.and.e%typ/=ty_real))return
        select case(e%kind)
        case(ex_literal)
            ok=.true.
        case(ex_variable)
            v=e%symbol
            if(v<1.or.v>p%prog%ns)return
            ok=p%prog%symbols(v)%is_parameter
        case(ex_unary)
            if(e%op=='+'.or.e%op=='-')then
                if(e%left<1.or.e%left>p%prog%ne)return
                if(p%prog%expressions(e%left)%kind/=ex_literal)return
                ok=complex_literal_part(p,e%left)
            end if
        end select
        end associate
    end function
    recursive integer function primary(p) result(root)
        type(parser_t),intent(inout)::p
        type(expr_t)::e
        integer::k,ios,a,b,pos,rkind,t,c,base,owner_level
        type(value_t)::rv,iv
        real(real64)::re,im
        logical::boz_handled
        character(:),allocatable::s,suffix
        real(real32)::single_value
        root=0
        if(p%diag%code/=0) return
        e%line=p%tokens(p%p)%line; e%column=p%tokens(p%p)%column
        s=peek(p); k=p%tokens(p%p)%kind
        if(take(p,'[')) then
            root=array_constructor(p,e,.false.);return
        end if
        if(take(p,'(')) then
            if(take(p,'/')) then
                root=array_constructor(p,e,.true.);return
            end if
            root=expression(p,0)
            if(p%diag%code/=0) return
            if(take(p,',')) then
                a=root;b=expression(p,0)
                call expect(p,')')
                if(p%diag%code/=0) return
                if(.not.complex_literal_part(p,a).or..not.complex_literal_part(p,b)) then
                    call error(p,'COMPLEX literal components require signed INTEGER/REAL constants');return
                end if
                call evaluate_constant(p%prog,a,rv,p%diag)
                call evaluate_constant(p%prog,b,iv,p%diag)
                if(p%diag%code/=0) return
                re=rv%r;im=iv%r;rkind=4
                if(rv%tag==ty_integer) re=real(rv%i,real64)
                if(iv%tag==ty_integer) im=real(iv%i,real64)
                if(rv%tag==ty_real) rkind=rv%real_kind
                if(iv%tag==ty_real) rkind=max(rkind,iv%real_kind)
                e%kind=ex_literal;e%typ=ty_complex;e%real_kind=rkind
                e%value%tag=ty_complex;e%value%real_kind=rkind
                e%left=a;e%right=b;e%value%c=cmplx(re,im,kind=real64)
                if(rkind==4) e%value%c=cmplx(cmplx(re,im,kind=real32),kind=real64)
                root=add_expr(p,e)
            else
                call expect(p,')')
                if(p%diag%code==0) p%prog%expressions(root)%parenthesized=.true.
            end if
            return
        end if
        rkind=4
        if(k==tk_integer.or.k==tk_real) then
            pos=index(s,'_')
            if(pos>0) then
                suffix=s(pos+1:); s=s(:pos-1)
                if(index(lower(s),'d')>0) then
                    call error(p,'D exponent literals cannot have an explicit kind suffix'); return
                end if
                if(len(suffix)==0) then
                    call error(p,'Missing literal kind suffix'); return
                end if
                if(digit(suffix(1:1))) then
                    read(suffix,*,iostat=ios) rkind
                    if(ios/=0) then
                        call error(p,'Invalid literal kind suffix'); return
                    end if
                else
                    a=find_symbol(p,lower(suffix))
                    if(a==0) then
                        call error(p,'Undefined literal kind parameter: '//suffix); return
                    end if
                    if(.not.p%prog%symbols(a)%is_parameter.or.p%prog%symbols(a)%typ/=ty_integer) then
                        call error(p,'Literal kind suffix must be an INTEGER PARAMETER'); return
                    end if
                    rkind=0
                    if(p%prog%symbols(a)%constant_value%i==4_int64.or. &
                       p%prog%symbols(a)%constant_value%i==8_int64) rkind=int(p%prog%symbols(a)%constant_value%i)
                end if
            else if(index(lower(s),'d')>0) then
                rkind=8
            end if
            if(rkind/=4.and.rkind/=8) then
                if(k==tk_integer)then
                    call error(p,'Only INTEGER literal kinds 4 and 8 are supported')
                else
                    call error(p,'Only REAL literal kinds 4 and 8 are supported')
                end if
                return
            end if
        end if
        select case(k)
        case(tk_integer)
            e%kind=ex_literal; e%typ=ty_integer; e%value%tag=ty_integer
            read(s,*,iostat=ios) e%value%i
            if(ios/=0) then
                call error(p,'INTEGER literal out of range'); return
            end if
            e%real_kind=rkind; e%value%real_kind=rkind
            if(rkind==4.and.e%value%i>2147483647_int64) then
                call error(p,'Default INTEGER literal exceeds 32-bit range'); return
            end if
        case(tk_real)
            e%kind=ex_literal; e%typ=ty_real; e%value%tag=ty_real
            e%real_kind=rkind; e%value%real_kind=rkind
            if(rkind==4) then
                read(s,*,iostat=ios) single_value
                e%value%r=real(single_value,real64)
            else
                read(s,*,iostat=ios) e%value%r
            end if
            if(ios/=0) then
                call error(p,'REAL literal out of range'); return
            end if
            if(.not.ieee_is_finite(e%value%r)) then
                call error(p,'Non-finite REAL literal'); return
            end if
        case(tk_string)
            e%kind=ex_literal; e%typ=ty_character; e%value%tag=ty_character; e%value%s=s
            if(p%tokens(p%p+1)%text=='(') then
                p%p=p%p+2
                e%kind=ex_substring
                if(peek(p)/=':') e%left=section_integer(p)
                if(p%diag%code/=0) return
                call expect(p,':')
                if(p%diag%code/=0) return
                if(peek(p)/=')') e%right=section_integer(p)
                if(p%diag%code/=0) return
                call expect(p,')')
                root=add_expr(p,e);return
            end if
        case(tk_name)
            p%p=p%p+1
            do owner_level=p%constructor_depth,1,-1
                if(s/=p%constructor_names(owner_level)) cycle
                if(peek(p)=='('.or.peek(p)=='%') then
                    call error(p,'Constructor implied-DO index is a scalar INTEGER value');return
                end if
                e%kind=ex_constructor_index;e%typ=ty_integer
                e%symbol=p%constructor_symbols(owner_level)
                e%real_kind=p%prog%symbols(e%symbol)%real_kind
                e%constructor_owner=p%constructor_owners(owner_level)
                root=add_expr(p,e);return
            end do
            e%symbol=find_symbol(p,s)
            a=statement_function_slot(p%prog,e%symbol)
            if(a>0)then
                c=a
                call expect(p,'(')
                if(p%diag%code/=0)return
                b=expression(p,0)
                call expect(p,')')
                if(p%diag%code/=0)return
                a=p%prog%statement_functions(c)%dummy
                associate(x=>p%prog%expressions(b),d=>p%prog%symbols(a),f=>p%prog%symbols(e%symbol))
                if(x%rank/=0.or.x%typ/=ty_real.or.x%real_kind/=d%real_kind)then
                    call error(p,'Statement function actual must match the scalar REAL dummy kind');return
                end if
                e%kind=ex_statement_function;e%typ=ty_real;e%real_kind=f%real_kind;e%symbol=c;e%left=b
                end associate
                root=add_expr(p,e)
                return
            end if
            if(e%symbol>0)then
                if(p%prog%symbols(e%symbol)%typ==ty_callback)then
                    if(valid_callback_dummy(p%prog,e%symbol))then
                        a=p%prog%symbols(e%symbol)%callback_signature
                        if(any(p%prog%callback_signatures(a)%profile== &
                           [callback_profile_weighted_function,callback_profile_real_scalar_function]))then
                            call expect(p,'(')
                            if(p%diag%code/=0)return
                            b=expression(p,0)
                            if(p%diag%code/=0)return
                            c=0
                            if(p%prog%callback_signatures(a)%n==2)then
                                call expect(p,',')
                                if(p%diag%code/=0)return
                                c=expression(p,0)
                                if(p%diag%code/=0)return
                            end if
                            call expect(p,')')
                            if(p%diag%code/=0)return
                            e%kind=ex_weighted_callback_call;e%typ=ty_real;e%real_kind=p%prog%callback_signatures(a)%kinds(1)
                            e%rank=0;e%args=[b]
                            if(c>0)e%args=[b,c]
                            root=add_expr(p,e)
                            if(.not.valid_weighted_callback_expr(p%prog,root))then
                                if(size(e%args)==2)then
                                    call error(p,'Point/weight callback requires a saved REAL vector section and matching private scalar weight')
                                else
                                    call error(p,'Objective callback requires a checked same-kind read-only REAL argument')
                                end if
                            end if
                            return
                        end if
                        if(p%prog%callback_signatures(a)%profile==callback_profile_rank1_function)then
                            if(.not.take(p,'('))then
                                call error(p,'Array-valued FUNCTION callback requires an array expression operand');return
                            end if
                            b=expression(p,0)
                            call expect(p,')')
                            if(p%diag%code/=0)return
                            e%kind=ex_rank1_callback_call;e%typ=ty_real;e%real_kind=p%prog%callback_signatures(a)%kinds(1)
                            e%rank=1;e%extent=-1_int64;e%args=[b]
                            root=add_expr(p,e)
                            if(.not.valid_rank1_callback_expr(p%prog,root)) &
                                call error(p,'Array-valued FUNCTION callback requires one checked same-kind read-only REAL vector')
                            return
                        end if
                    end if
                end if
            end if
            if(e%symbol==0.and.p%main_matrix_metric_rhs.and.peek(p)=='(')then
                do a=1,p%prog%ns
                    if(p%prog%symbols(a)%name/=s)cycle
                    if(.not.valid_main_host_matrix_symbol(p%prog,a,p%scope,p%lexical_block,section=.true.))cycle
                    if(p%prog%symbols(a)%rank/=2.or.p%prog%symbols(a)%typ/=ty_real.or. &
                       p%prog%symbols(a)%real_kind/=8)cycle
                    p%p=p%p+1
                    e=expr_t(kind=ex_section,typ=ty_real,real_kind=8,rank=1,extent=-1_int64,symbol=a, &
                        line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    e%left=section_integer(p)
                    call expect(p,':');call expect(p,',')
                    if(p%diag%code/=0)return
                    e%left2=section_integer(p)
                    call expect(p,')')
                    if(p%diag%code/=0)return
                    root=add_expr(p,e,main_matrix_actual=.true.)
                    if(.not.valid_main_host_metric_section(p%prog,root)) &
                        call error(p,'MAIN host metric source requires an exact bounded suffix and scalar column')
                    return
                end do
            end if
            if(e%symbol>0)then
                if(valid_ieee_finite_import(p%prog%symbols(e%symbol)))then
                    call expect(p,'(')
                    if(p%diag%code/=0)return
                    e%kind=ex_call;e%op='ieee_is_finite';e%typ=ty_logical
                    c=e%symbol;e%symbol=0
                    call actual_arguments(p,e,'ieee_is_finite')
                    e%symbol=c
                    if(p%diag%code/=0)return
                    root=add_expr(p,e)
                    if(.not.valid_ieee_finite_call(p%prog,root)) &
                        call error(p,'IEEE_IS_FINITE requires one scalar REAL argument of kind 4 or 8')
                    return
                end if
            end if
            if(take(p,'(')) then
                if(e%symbol/=0.and.p%scope>0.and.p%lexical_block==0)then
                    a=0
                    if(p%prog%symbols(e%symbol)%rank==0.and. &
                       any(p%prog%symbols(e%symbol)%typ==[ty_integer,ty_real,ty_logical,ty_character])) &
                        a=find_procedure(p,s,allow_external=.true.)
                    if(a>0)then
                        if(scoped_numeric_external_declaration(p%prog,a,p%scope)==e%symbol)then
                            e%symbol=a;e%kind=ex_user_call
                            call actual_arguments(p,e,s)
                            if(p%diag%code/=0)return
                            call user_call_type(p,e)
                            root=add_expr(p,e)
                            if(p%diag%code/=0)return
                            if(.not.valid_typed_external_function_call(p%prog,p%prog%expressions(root),require_effects=.false.)) &
                                call error(p,'Scoped typed external function requires matching read-only numeric arguments')
                            return
                        end if
                    end if
                end if
                if(e%symbol/=0) then
                    e%left=array_subscript(p,e%symbol,e%right,e%third)
                    if(p%diag%code/=0) return
                    if(p%prog%expressions(e%left)%kind==ex_gather_rows) then
                        root=e%left
                        if(valid_readonly_record_gather(p%prog,root,nested=.true.))then
                            if(.not.take(p,'%'))then
                                call error(p,'Nested record gather requires a scalar flat child');return
                            end if
                            base=root;t=p%prog%expressions(base)%typ
                            c=find_component(p,t,peek(p))
                            if(p%diag%code/=0)return
                            e=expr_t(kind=ex_nested_child_gather,typ=p%prog%derived_types(t-ty_derived_base)%component_types(c), &
                                rank=1,extent=-1_int64,left=base,symbol=c,line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                            p%p=p%p+1
                            root=add_expr(p,e)
                            if(p%diag%code/=0)return
                            if(.not.valid_nested_child_gather(p%prog,root)) &
                                call error(p,'Nested record gather requires a scalar flat child')
                        end if
                        return
                    end if
                    if(p%prog%expressions(e%left)%kind==ex_section.or. &
                       p%prog%expressions(e%left)%kind==ex_substring) then
                        root=e%left; return
                    end if
                    e%kind=ex_element; e%typ=p%prog%symbols(e%symbol)%typ
                    e%real_kind=p%prog%symbols(e%symbol)%real_kind
                    root=add_expr(p,e)
                    if(e%typ==ty_complex.and.peek(p)=='%') then
                        p%p=p%p+1
                        base=root;root=complex_part_suffix(p,base)
                    else if(is_derived_type(e%typ).and.take(p,'%')) then
                        base=root;root=derived_component_suffix(p,base)
                    else if(valid_selected_nested_owner_element(p%prog,root))then
                        ! A complete cell is provisional until its exact
                        ! required input function slot is proved.
                        return
                    else if(valid_local_nested_record_array(p%prog,e%symbol,p%scope).or. &
                            valid_nested_record_dummy_element(p%prog,root).or.valid_structured_record_vector_out_dummy(p%prog,e%symbol))then
                        call error(p,'Nested record array element requires a primitive scalar field selection')
                    else if(valid_matrix_comparison_operand(p%prog,root))then
                        ! The shared use graph proves the complete operator
                        ! before a provisional scalar cell can be consumed.
                        return
                    else if(is_derived_type(e%typ).and.p%prog%symbols(e%symbol)%rank==2)then
                        call error(p,'Record matrix element requires a primitive scalar field selection')
                    else if(take(p,'(')) then
                        root=element_substring(p,root)
                    end if
                    return
                end if
                t=find_derived(p,s)
                if(t/=0) then
                    if(type_has_nested_scalar_components(p%prog,t).and.p%record_parameter_type/=ty_derived_base+t)then
                        call error(p,'Structure constructors with nested scalar components are supported only for PARAMETER');return
                    end if
                    if(type_has_array_components(p%prog,t))then
                        call error(p,'Structure constructors with array components are unsupported');return
                    end if
                    e%kind=ex_record;e%typ=ty_derived_base+t;allocate(e%args(0))
                    if(peek(p)/=')') then
                        do while(p%diag%code==0)
                            a=expression(p,0);if(p%diag%code/=0) return
                            c=size(e%args)+1
                            if(c>p%prog%derived_types(t)%ncomponents) then
                                call error(p,'Too many structure constructor arguments');return
                            end if
                            if(p%prog%expressions(a)%rank/=0) call error(p,'Structure components must be scalar')
                            call assignment_types(p,p%prog%derived_types(t)%component_types(c),p%prog%expressions(a)%typ)
                            e%args=[e%args,a]
                            if(.not.take(p,',')) exit
                        end do
                    end if
                    call expect(p,')')
                    do c=size(e%args)+1,p%prog%derived_types(t)%ncomponents
                        if(p%prog%derived_types(t)%component_initializers(c)==0) &
                            call error(p,'Omitted structure component requires a default initializer')
                    end do
                    root=add_expr(p,e);return
                end if
                e%kind=ex_call; e%op=s
                e%generic_id=find_generic(p,s)
                if(e%generic_id==0) e%symbol=find_procedure(p,s,allow_public_export=.true.)
                if(p%diag%code/=0) return
                if(e%symbol==0.and.e%generic_id==0.and.p%scope==0.and.p%lexical_block==0)then
                    c=main_external_interface_name(p%prog,s)
                    if(c>0)then
                        a=p%prog%main_external_interfaces(c)%procedure
                        if(main_weighted_callback_target(p%prog,a)==c)then
                            if(p%prog%main_external_interfaces(c)%rank1_signature%n==1)e%symbol=a
                        end if
                        if(main_rank1_function_interface_target(p%prog,a)==c)e%symbol=a
                        if(main_scalar_function_interface_target(p%prog,a)==c)e%symbol=a
                    end if
                    c=typed_external_function_slot(p%prog,s)
                    if(c>0)then
                        e%symbol=p%prog%typed_external_functions(c)%procedure
                        if(e%symbol==0)then
                            call error(p,'Typed EXTERNAL function cannot be called during a declaration initializer');return
                        end if
                    end if
                end if
                if(s=='sum'.and.e%symbol==0.and.e%generic_id==0)then
                    root=record_member_sum_argument(p,e%line,e%column)
                    if(root/=0.or.p%diag%code/=0)return
                end if
                if(s=='int'.and.e%symbol==0.and.e%generic_id==0)then
                    call boz_int_arguments(p,e,boz_handled)
                    if(p%diag%code/=0)return
                    if(boz_handled)then
                        root=add_expr(p,e);return
                    end if
                end if
                call actual_arguments(p,e,s)
                if(p%diag%code/=0) return
                if(e%kind==ex_user_call.and.e%symbol==0)then
                    if(peek(p)/=')')then
                        call error(p,'Deferred generic must be the complete rank-one local INTEGER upper bound');return
                    end if
                    if(p%n_forward_compound_bounds>=max_forward_compound_bounds)then
                        call error(p,'Deferred compound generic specification bound limit exceeded (128)');return
                    end if
                    root=add_expr(p,e)
                    if(p%diag%code/=0)return
                    p%n_forward_compound_bounds=p%n_forward_compound_bounds+1
                    p%forward_compound_root(p%n_forward_compound_bounds)=root
                    return
                end if
                if(e%symbol/=0) then
                    e%kind=ex_user_call; e%op=''
                    call user_call_type(p,e)
                else
                    call call_type(p,e,s)
                end if
                root=add_expr(p,e)
                if(p%diag%code/=0)return
                if(e%kind==ex_user_call.and.e%symbol>0)then
                    if(standalone_external_procedure(p%prog%procedures(e%symbol)))then
                        if(.not.valid_typed_external_function_call(p%prog,p%prog%expressions(root), &
                            require_effects=scoped_module_scalar_function_slot(p%prog,p%scope,e%symbol)==0.and. &
                                scoped_vector_interface_name(p%prog,p%scope,p%prog%procedures(e%symbol)%name)==0.and. &
                                .not.quad_driver_formals(p%prog,e%symbol)))then
                            call error(p,'Typed EXTERNAL function requires a directly visible matching interface and supported operands');return
                        end if
                    end if
                end if
                if(e%kind==ex_call.and.e%op=='command_argument_count')then
                    if(.not.valid_command_argument_count(p%prog,root)) &
                        call error(p,'Unsupported COMMAND_ARGUMENT_COUNT expression')
                end if
                return
            end if
            e%symbol=find_symbol(p,s)
            if(e%symbol==0)then
                a=contained_main_row_symbol(p%prog,s,p%scope)
                if(contained_main_row_value_symbol(p%prog,a,p%scope,p%lexical_block))e%symbol=a
            end if
            if(e%symbol==0)call add_implicit_procedure_scalar(p,p%p-1,e%symbol)
            if(e%symbol==0) then
                call error(p,'Undeclared variable: '//s); return
            end if
            c=e%symbol
            call set_variable_expr(p,c,e)
            root=add_expr(p,e)
            if(take(p,'%')) then
                if(e%typ==ty_complex) then
                    base=root;root=complex_part_suffix(p,base);return
                end if
                if(e%typ==ty_character.and.peek(p)=='len') then
                    if(p%tokens(p%p+1)%text=='(') then
                        call error(p,'CHARACTER %LEN inquiry takes no arguments');return
                    end if
                    base=root
                    e=expr_t(kind=ex_call,op='len',args=[base], &
                        line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    p%p=p%p+1
                    call call_type(p,e,'len')
                    root=add_expr(p,e);return
                end if
                if(p%tokens(p%p+1)%text=='(') then
                    t=e%typ-ty_derived_base
                    if(t>=1.and.t<=p%prog%nt)then
                        do c=1,p%prog%derived_types(t)%ncomponents
                            if(p%prog%derived_types(t)%component_names(c)/=peek(p))cycle
                            if(p%prog%derived_types(t)%component_ranks(c)<=0)exit
                            base=root;root=derived_component_suffix(p,base);return
                        end do
                    end if
                    c=find_binding(p,e%typ,peek(p));if(p%diag%code/=0) return
                    base=root;e=expr_t(kind=ex_user_call,symbol=p%prog%derived_types(t)%binding_procedures(c), &
                        bound_type=t,bound_binding=c,line=e%line,column=e%column)
                    p%p=p%p+1;call expect(p,'(');call actual_arguments(p,e,'',base)
                    call user_call_type(p,e);root=add_expr(p,e);return
                end if
                base=root;root=derived_component_suffix(p,base)
            end if
            return
        case(tk_op)
            if(s/='.true.'.and.s/='.false.') then
                call error(p,'Expected expression operand, found '//s); return
            end if
            e%kind=ex_literal; e%typ=ty_logical; e%value%tag=ty_logical; e%value%l=s=='.true.'
        case default
            call error(p,'Expected expression operand, found '//s); return
        end select
        p%p=p%p+1; root=add_expr(p,e)
    end function
    integer function record_member_sum_argument(p,lin,col) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::lin,col
        type(expr_t)::b,e
        integer::s,t,c,start,base
        root=0
        start=p%p
        if(p%scope<=0.or.p%lexical_block/=0.or.start+3>size(p%tokens))return
        if(p%tokens(start)%kind/=tk_name.or.p%tokens(start+1)%text/='%'.or. &
           p%tokens(start+2)%kind/=tk_name.or.p%tokens(start+3)%text/=')')return
        s=find_symbol(p,p%tokens(start)%text)
        if(.not.valid_assumed_shape_record_dummy(p%prog,s,require_membership=.true.))return
        if(p%prog%symbols(s)%scope/=p%scope.or.p%prog%symbols(s)%rank/=1.or.p%prog%symbols(s)%is_optional)return
        t=p%prog%symbols(s)%typ-ty_derived_base
        ! Flat numeric records retain their fused path. Mixed records use a
        ! verified detached component vector as the ordinary SUM operand.
        if(valid_mixed_char_record_array_element_type(p%prog,t))return
        ! Field resolution and raw metadata are proved again below.
        c=find_component(p,p%prog%symbols(s)%typ,p%tokens(start+2)%text)
        if(p%diag%code/=0)return
        if(p%prog%derived_types(t)%component_types(c)/=ty_real.or.p%prog%derived_types(t)%component_ranks(c)/=0)return
        call set_variable_expr(p,s,b)
        b%line=p%tokens(start)%line;b%column=p%tokens(start)%column
        base=add_expr(p,b)
        if(p%diag%code/=0)return
        e=expr_t(kind=ex_record_member_sum,typ=ty_real,real_kind=p%prog%derived_types(t)%component_kinds(c), &
                 line=lin,column=col,left=base,symbol=c)
        root=add_expr(p,e)
        if(p%diag%code/=0)return
        if(.not.valid_record_member_sum(p%prog,root))then
            call error(p,'SUM of record array field requires a flat REAL field and required rank-one INTENT(IN) dummy')
            return
        end if
        p%p=start+4
    end function

    subroutine set_variable_expr(p,s,e)
        type(parser_t),intent(in)::p
        integer,intent(in)::s
        type(expr_t),intent(inout)::e
        e%symbol=s
        e%rank=p%prog%symbols(s)%rank
        if(e%rank==1) e%extent=max(0_int64, &
            p%prog%symbols(s)%upper_bound-p%prog%symbols(s)%lower_bound+1_int64)
        if(e%rank>=2) then
            e%dims=symbol_dims(p%prog%symbols(s)); e%extent=shape_size(e%dims)
        end if
        if(e%rank>0.and.(p%prog%symbols(s)%is_associate.or.p%prog%symbols(s)%assumed_shape.or.p%prog%symbols(s)%is_automatic.or. &
                         p%prog%symbols(s)%is_allocatable.or.p%prog%symbols(s)%is_pointer)) then
            e%extent=-1_int64
            if(e%rank>=2) e%dims=-1_int64
        end if
        e%kind=ex_variable; e%typ=p%prog%symbols(s)%typ
        e%real_kind=p%prog%symbols(s)%real_kind
    end subroutine

    recursive integer function derived_component_suffix(p,base,stop_at_owned_array) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::base
        logical,intent(in),optional::stop_at_owned_array
        type(expr_t)::e
        integer::c,t,j,indices(2),whole
        logical::descriptor_only
        descriptor_only=.false.
        if(present(stop_at_owned_array))descriptor_only=stop_at_owned_array
        root=0
        if(p%prog%expressions(base)%rank/=0) then
            if(.not.descriptor_only.and.p%prog%expressions(base)%kind==ex_variable.and. &
               valid_mixed_projection_owner(p%prog,p%prog%expressions(base)%symbol,p%scope,.false.))then
                t=p%prog%expressions(base)%typ-ty_derived_base
                c=find_component(p,p%prog%expressions(base)%typ,peek(p))
                if(p%diag%code/=0)return
                if(p%prog%derived_types(t)%component_types(c)==ty_real.and. &
                   p%prog%derived_types(t)%component_kinds(c)==8)then
                    e=expr_t(kind=ex_mixed_record_real_projection,typ=ty_real,real_kind=8,rank=1,extent=-1_int64, &
                        left=base,symbol=c,line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    p%p=p%p+1
                    root=add_expr(p,e)
                    if(p%diag%code/=0)return
                    if(.not.valid_mixed_record_real_projection(p%prog,root).or.peek(p)=='('.or.peek(p)=='%') &
                        call error(p,'Projected REAL(8) field requires a complete private mixed record vector')
                    return
                end if
            end if
            if(p%integer_projection_parse.and..not.descriptor_only.and.p%prog%expressions(base)%kind==ex_variable.and. &
               valid_assumed_shape_record_dummy(p%prog,p%prog%expressions(base)%symbol,require_membership=.true.))then
                t=p%prog%expressions(base)%typ-ty_derived_base
                if(valid_record_array_leaf_type(p%prog,t))then
                    c=find_component(p,p%prog%expressions(base)%typ,peek(p))
                    if(p%diag%code/=0)return
                    if(p%prog%derived_types(t)%component_types(c)==ty_integer.and. &
                       p%prog%derived_types(t)%component_kinds(c)==4)then
                        e=expr_t(kind=ex_readonly_integer_projection,typ=ty_integer,rank=1,extent=-1_int64, &
                            left=base,symbol=c,line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                        p%p=p%p+1
                        root=add_expr(p,e)
                        if(p%diag%code/=0)return
                        if(.not.valid_readonly_integer_projection(p%prog,root).or.peek(p)=='('.or.peek(p)=='%') &
                            call error(p,'Projected INTEGER field requires a whole read-only flat record dummy')
                        return
                    end if
                end if
            end if
            if(.not.descriptor_only.and.p%prog%expressions(base)%kind==ex_variable.and. &
               valid_nested_record_dummy(p%prog,p%prog%expressions(base)%symbol))then
                t=p%prog%expressions(base)%typ-ty_derived_base
                c=find_component(p,p%prog%expressions(base)%typ,peek(p))
                if(p%diag%code/=0)return
                if(is_derived_type(p%prog%derived_types(t)%component_types(c)))then
                    e=expr_t(kind=ex_nested_child_projection,typ=p%prog%derived_types(t)%component_types(c), &
                        rank=1,extent=-1_int64,left=base,symbol=c,line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
                    p%p=p%p+1
                    root=add_expr(p,e)
                    if(p%diag%code/=0)return
                    if(.not.valid_nested_child_projection(p%prog,root).or.peek(p)=='('.or.peek(p)=='%') &
                        call error(p,'Nested child projection requires a whole readonly vector and one flat scalar child')
                    return
                end if
            end if
            call error(p,'Derived component requires scalar record or scalar array element');return
        end if
        t=p%prog%expressions(base)%typ-ty_derived_base
        c=find_component(p,p%prog%expressions(base)%typ,peek(p))
        if(p%diag%code/=0)return
        e=expr_t(kind=ex_component,left=base,symbol=c, &
            typ=p%prog%derived_types(t)%component_types(c), &
            real_kind=p%prog%derived_types(t)%component_kinds(c), &
            character_len=p%prog%derived_types(t)%component_lengths(c), &
            line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
        e%rank=p%prog%derived_types(t)%component_ranks(c)
        if(e%rank>0)then
            if((p%prog%expressions(base)%kind/=ex_variable.and.p%prog%expressions(base)%kind/=ex_component_element.and. &
                p%prog%expressions(base)%kind/=ex_element).or.p%prog%expressions(base)%parenthesized)then
                call error(p,'Array component requires a whole scalar record owner');return
            end if
            e%extent=-1_int64
            if(e%rank==2)e%dims=-1_int64
        end if
        p%p=p%p+1
        root=add_expr(p,e)
        if(p%diag%code/=0)return
        if(e%rank>0.and.(p%prog%expressions(base)%kind==ex_component_element.or. &
                         p%prog%expressions(base)%kind==ex_element))then
            if(.not.valid_element_owned_array(p%prog,root).and. &
               .not.valid_intrinsic_owning_component_array(p%prog,root))then
                call error(p,'Unsupported array component of a selected record element');return
            end if
            if(descriptor_only)return
        end if
        if(is_derived_type(e%typ).and.e%rank==0)then
            if(p%prog%expressions(base)%kind==ex_component_element)then
                if(.not.valid_nested_record_array_component(p%prog,root))then
                    call error(p,'Record-array elements allow only one nested plain scalar record level');return
                end if
            end if
            if(.not.take(p,'%'))then
                ! This is a provisional value only. Argument association and
                ! the closed-use graph independently constrain its consumers.
                if(valid_selected_nested_scalar_value(p%prog,root))return
                if(p%nested_output_parse.and.valid_named_write_field(p%prog,root,p%scope,.false.))return
                call error(p,'Nested scalar record components require a scalar leaf field selection');return
            end if
            whole=root
            root=derived_component_suffix(p,whole)
            if(p%diag%code/=0)return
            if(.not.valid_record_component_field(p%prog,root).and..not.valid_record_parameter_component(p%prog,root)) &
                call error(p,'Nested scalar record component requires an owned record or named constant and a plain scalar field')
            return
        end if
        if(e%rank>0.and.take(p,'('))then
            whole=root;indices=0
            do j=1,e%rank
                if(j==2.and.e%rank==2.and.take(p,':'))then
                    call expect(p,')')
                    if(p%diag%code/=0)return
                    e=expr_t(kind=ex_component_row,left=whole,right=indices(1), &
                        typ=e%typ,real_kind=e%real_kind,rank=1,extent=-1_int64,line=e%line,column=e%column)
                    root=add_expr(p,e)
                    if(.not.valid_component_row_expression(p%prog,root)) &
                        call error(p,'Component row requires rank-two numeric/LOGICAL array and independent scalar INTEGER row index')
                    return
                end if
                indices(j)=section_integer(p)
                if(p%diag%code/=0)return
                if(j<e%rank)call expect(p,',')
            end do
            call expect(p,')')
            if(p%diag%code/=0)return
            e=expr_t(kind=ex_component_element,left=whole,right=indices(1),third=indices(2), &
                typ=e%typ,real_kind=e%real_kind,character_len=e%character_len,line=e%line,column=e%column)
            root=add_expr(p,e)
            if(is_derived_type(e%typ))then
                if(.not.take(p,'%'))then
                    call error(p,'Record component elements require a scalar field selection');return
                end if
                whole=root
                root=derived_component_suffix(p,whole,stop_at_owned_array=descriptor_only)
                if(p%diag%code/=0)return
                if(valid_element_owned_array(p%prog,root))return
                if(.not.valid_record_component_field(p%prog,root)) &
                    call error(p,'Record component element requires an independent scalar index and a plain scalar field')
            end if
        end if
    end function
    integer function complex_part_suffix(p,base) result(root)
        type(parser_t),intent(inout)::p
        integer,intent(in)::base
        type(expr_t)::e
        integer::selector
        root=0
        if(p%diag%code/=0) return
        if(peek(p)=='re') then
            selector=1
        else if(peek(p)=='im') then
            selector=2
        else
            call error(p,'COMPLEX component selector must be %RE or %IM');return
        end if
        associate(x=>p%prog%expressions(base))
        if(x%typ/=ty_complex.or.(x%kind/=ex_variable.and.x%kind/=ex_element)) then
            call error(p,'Complex part requires a COMPLEX variable or scalar element');return
        end if
        e=expr_t(kind=ex_complex_part,left=base,symbol=selector,typ=ty_real, &
            real_kind=x%real_kind,rank=x%rank,extent=x%extent,dims=x%dims, &
            line=p%tokens(p%p)%line,column=p%tokens(p%p)%column)
        end associate
        p%p=p%p+1
        root=add_expr(p,e)
    end function

    ! Parser-only reservation for a prospective constructor control. Look
    ! only at subsequent declaration statements in the same MAIN specification
    ! part, and admit no attributes, shapes, initializer or kind expression.
    ! The declaration is still consumed normally at its own source position.
    integer function forward_constructor_counter(p,name) result(symbol)
        type(parser_t),intent(inout)::p
        character(*),intent(in)::name
        integer::k,ending,at,limit,rk,which,j
        symbol=0
        if(.not.p%forward_constructor_context.or..not.p%main_default_implicit.or.p%scope/=0.or.p%lexical_block/=0)return
        if(len(name)<1.or.len(name)>63.or.reserved(name).or.name==trim(p%prog%name))return
        ! A source-later declaration may only confirm the type and kind
        ! already supplied by the default implicit map at the constructor.
        if(iachar(name(1:1))<iachar('i').or.iachar(name(1:1))>iachar('n'))return
        do j=1,p%prog%ns
            if(p%pending_constructor_declaration(j)==0.or.p%prog%symbols(j)%name/=name)cycle
            symbol=j;return
        end do
        limit=min(p%n-1,p%p+max_forward_counter_scan)
        k=p%p
        do while(k<limit)
            if(p%tokens(k)%kind==tk_eol)exit
            k=k+1
        end do
        if(p%tokens(k)%kind/=tk_eol)return
        k=k+1
        do while(k<limit)
            if(p%tokens(k)%kind==tk_eol)then
                k=k+1;cycle
            end if
            if(p%tokens(k+1)%text==':'.or.declaration_type_at(p,k)==0)return
            ending=k+1
            do while(ending<=limit)
                if(p%tokens(ending)%kind==tk_eol)exit
                ending=ending+1
            end do
            if(ending>limit)return
            if(p%tokens(k)%text=='integer')then
                at=k+1;rk=4
                if(p%tokens(at)%text=='(')then
                    at=at+1
                    if(at+2<ending)then
                        if(p%tokens(at)%text=='kind'.and.p%tokens(at+1)%text=='=')at=at+2
                    end if
                    if(at+1>=ending)then
                        rk=0
                    else if(p%tokens(at+1)%text/=')'.or.p%tokens(at)%kind/=tk_integer)then
                        rk=0
                    else
                        select case(p%tokens(at)%text)
                        case('4');rk=4
                        case default;rk=0
                        end select
                    end if
                    at=min(at+2,ending)
                end if
                if(p%tokens(at)%text=='::')at=at+1
                if(rk/=0.and.at<ending)then
                    which=0
                    do
                        if(p%tokens(at)%kind/=tk_name)exit
                        if(p%tokens(at)%text==name)then
                            if(which/=0)exit ! Duplicate in this declaration.
                            which=at
                        end if
                        at=at+1
                        if(at==ending)then
                            if(which==0)exit
                            if(p%prog%ns==max_symbols)then
                                call error(p,'Symbol limit exceeded for forward constructor counter');return
                            end if
                            p%prog%ns=p%prog%ns+1;symbol=p%prog%ns
                            p%prog%symbols(symbol)=symbol_t(name=name,typ=ty_integer,real_kind=rk, &
                                line=p%tokens(which)%line,column=p%tokens(which)%column)
                            p%pending_constructor_declaration(symbol)=which
                            p%pending_constructor_count=p%pending_constructor_count+1
                            return
                        end if
                        if(p%tokens(at)%text/=','.or.at+1==ending)exit
                        at=at+1
                    end do
                end if
            end if
            k=ending+1
        end do
    end function
    recursive integer function constructor_item(p,typed_character,character_len) result(root)
        type(parser_t),intent(inout)::p
        logical,intent(in)::typed_character
        integer,intent(in)::character_len
        type(expr_t)::e
        type(value_t)::step_value
        type(diagnostic_t)::step_diag
        integer::j,level,control,s,a,n,slot,known_length
        root=0;known_length=-1
        if(.not.output_do_ahead(p)) then
            root=expression(p,0);return
        end if
        if(p%constructor_depth>=max_constructor_do_depth) then
            call error(p,'Constructor implied-DO nesting limit exceeded (8)');return
        end if
        level=0;control=0
        do j=p%p,p%n-2
            if(p%tokens(j)%kind/=tk_op) cycle
            if(p%tokens(j)%text=='(') level=level+1
            if(p%tokens(j)%text==')') level=level-1
            if(level/=1.or.p%tokens(j)%text/=',') cycle
            if(p%tokens(j+1)%kind==tk_name.and.p%tokens(j+2)%text=='=') then
                control=j+1;exit
            end if
        end do
        if(control==0) then
            call error(p,'Invalid constructor implied-DO control');return
        end if
        s=find_symbol(p,p%tokens(control)%text)
        if(s==0.and.p%diag%code==0)s=forward_constructor_counter(p,p%tokens(control)%text)
        if(s==0) then
            call error(p,'Constructor implied-DO requires a declared scalar INTEGER index');return
        end if
        associate(v=>p%prog%symbols(s))
        if(v%typ/=ty_integer.or.v%rank/=0.or.v%is_parameter.or.v%is_intrinsic.or. &
           (v%real_kind/=4.and.v%real_kind/=8)) then
            call error(p,'Constructor implied-DO requires a non-PARAMETER scalar INTEGER index');return
        end if
        end associate
        if(any(p%constructor_names(:p%constructor_depth)==p%tokens(control)%text)) then
            call error(p,'Nested constructor implied-DO indices must have distinct names');return
        end if
        e%kind=ex_constructor_do;e%symbol=s;e%scope=p%scope;e%rank=1;e%extent=-1_int64
        ! This reserved root is replaced after parsing the body and controls.
        ! Preserve its lexical owner in that replacement, not just in add_expr.
        e%lexical_block=p%lexical_block
        e%line=p%tokens(p%p)%line;e%column=p%tokens(p%p)%column
        root=add_expr(p,e)
        if(p%diag%code/=0) return
        p%constructor_depth=p%constructor_depth+1;slot=p%constructor_depth
        p%constructor_owners(slot)=root;p%constructor_symbols(slot)=s
        p%constructor_names(slot)=p%tokens(control)%text
        allocate(e%args(0))
        if(typed_character) then
            e%typ=ty_character;e%character_len=character_len;e%op='character'
        end if
        call expect(p,'(')
        do while(p%diag%code==0.and.p%p<control)
            a=constructor_item(p,typed_character,character_len)
            if(p%diag%code/=0) exit
            n=size(e%args)
            if(n>=64) then
                call error(p,'Constructor implied-DO object limit exceeded (64)');exit
            end if
            associate(child=>p%prog%expressions(a))
            if(child%rank<0.or.child%rank>3.or.child%typ<ty_integer.or.child%typ>ty_complex) then
                call error(p,'Constructor implied-DO items must be intrinsic scalars or arrays of rank 1 to 3');exit
            end if
            if(n==0.and..not.typed_character) then
                e%typ=child%typ;e%real_kind=child%real_kind;e%character_len=child%character_len
            end if
            if(child%typ/=e%typ.or.child%real_kind/=e%real_kind) then
                call error(p,'Constructor implied-DO items must have matching types and kinds');exit
            end if
            if(e%typ==ty_character.and..not.typed_character) then
                if(.not.constructor_length_item_supported(p%prog,a)) then
                    call error(p,'Untyped CHARACTER constructor requires descriptor-known item lengths');exit
                end if
                if(child%character_len>=0) then
                    if(known_length>=0.and.known_length/=child%character_len) then
                        call error(p,'Untyped CHARACTER constructor requires matching fixed item lengths');exit
                    end if
                    known_length=child%character_len
                end if
                if(child%character_len<0) e%character_len=-1
            end if
            end associate
            e%args=[e%args,a]
            call expect(p,',')
        end do
        if(p%diag%code==0) then
            p%p=control+1;call expect(p,'=')
            e%left=expression(p,0);call expect(p,',');e%right=expression(p,0)
            if(take(p,',')) e%stride=expression(p,0)
            call expect(p,')')
        end if
        p%constructor_depth=p%constructor_depth-1
        if(p%diag%code/=0) return
        p%prog%expressions(root)=e
        if(e%stride/=0) then
            if(bound_constant_expression(p%prog,e%stride,0)) then
                call evaluate_constant(p%prog,e%stride,step_value,step_diag)
                if(step_diag%code==0.and.step_value%tag==ty_integer) then
                    if(step_value%i==0_int64) then
                        call error(p,'Constructor implied-DO step is zero');return
                    end if
                end if
            end if
        end if
        if(slot==1) then
            if(.not.valid_constructor_do(p%prog,root)) &
                call error(p,'Invalid constructor implied-DO index scope, controls or body')
        end if
    end function
    recursive integer function array_constructor(p,e,slash) result(root)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        logical,intent(in)::slash
        integer::a,n,t,k,le,j,level,known_length
        integer(int64)::amount
        logical::typed
        root=0;known_length=-1;e%kind=ex_constructor;e%rank=1;e%extent=0_int64
        allocate(e%args(0))
        typed=peek(p)=='character'
        t=0
        select case(peek(p))
        case('integer');t=ty_integer
        case('real');t=ty_real
        case('complex');t=ty_complex
        case('logical');t=ty_logical
        case('character');t=ty_character
        end select
        ! INTEGER/REAL/LOGICAL are not reserved names. Recognize a type-spec
        ! only when the complete selector is followed by the explicit ::.
        if(t>0.and.t/=ty_character) then
            j=p%p+1;level=0
            if(p%tokens(j)%text=='(') then
                do while(j<size(p%tokens))
                    if(p%tokens(j)%text=='(') level=level+1
                    if(p%tokens(j)%text==')') level=level-1
                    j=j+1
                    if(level==0) exit
                end do
            end if
            typed=p%tokens(j)%text=='::'
        end if
        if(typed) then
            call type_specification(p,t,k,le)
            if(p%diag%code/=0) return
            e%typ=t
            if(t==ty_character) then
                if(k<0) then
                    call error(p,'Constructor CHARACTER length must be fixed');return
                end if
                e%character_len=k;e%length_expr=le;e%op='character'
            else
                if(le>0) then
                    if(p%prog%expressions(le)%kind/=ex_literal.and.p%prog%expressions(le)%kind/=ex_variable) then
                        call error(p,'Empty constructor KIND requires a literal or named INTEGER parameter');return
                    end if
                end if
                e%real_kind=k;e%constructor_kind_expr=le
                select case(t)
                case(ty_integer);e%op='integer'
                case(ty_real);e%op='real'
                case(ty_complex);e%op='complex'
                case(ty_logical);e%op='logical'
                end select
            end if
            call expect(p,'::')
            if(t/=ty_character.and.peek(p)/=']'.and..not.(slash.and.peek(p)=='/')) then
                call error(p,'Nonempty typed numeric/logical constructors are unsupported');return
            end if
        end if
        do while(p%diag%code==0)
            if(typed.and.p%tokens(p%p)%kind==tk_op.and.(peek(p)==']'.or.(slash.and.peek(p)=='/'))) then
                if(size(e%args)>0) call error(p,'Trailing comma in array constructor')
                exit
            end if
            a=constructor_item(p,typed.and.e%typ==ty_character,e%character_len)
            if(p%diag%code/=0) return
            n=size(e%args)
            if(n>=max_expression_operands) then
                call error(p,'Array constructor item limit exceeded');return
            end if
            associate(child=>p%prog%expressions(a))
            if(child%rank<0.or.child%rank>3) then
                call error(p,'Constructor items must be intrinsic scalars or arrays of rank 1 to 3');return
            end if
            if(n==0.and..not.typed) then
                e%typ=child%typ;e%real_kind=child%real_kind;e%character_len=child%character_len
            else if(child%typ/=e%typ.or.(numeric(e%typ).and.child%real_kind/=e%real_kind)) then
                call error(p,'Array constructor items must have matching types and REAL kinds');return
            end if
            if(e%typ==ty_character.and..not.typed) then
                if(.not.constructor_length_item_supported(p%prog,a)) then
                    call error(p,'Untyped CHARACTER constructor requires descriptor-known item lengths');return
                end if
                if(child%character_len>=0) then
                    if(known_length>=0.and.known_length/=child%character_len) then
                        call error(p,'Untyped CHARACTER constructor requires matching fixed item lengths');return
                    end if
                    known_length=child%character_len
                end if
                if(child%character_len<0) e%character_len=-1
            end if
            amount=1_int64
            if(child%rank>0) amount=child%extent
            if(amount<0.or.e%extent<0) then
                e%extent=-1_int64
            else
                if(amount>max_array_elements-e%extent)then
                    call error(p,'Array constructor element limit exceeded');return
                end if
                e%extent=e%extent+amount
                if(e%extent>max_array_elements) then
                    call error(p,'Array constructor element limit exceeded');return
                end if
            end if
            end associate
            e%args=[e%args,a]
            if(.not.take(p,',')) exit
        end do
        if(slash) then
            call expect(p,'/');call expect(p,')')
        else
            call expect(p,']')
        end if
        root=add_expr(p,e)
    end function
    ! Elemental operations accept scalar expansion or conformable rank-one
    ! operands. Extents, not the declared lower bounds, define conformance.
    ! Retain constraints from known-sized descendants even when another child
    ! makes the result dynamic (e.g. MAX(a3, section, a4)).
    recursive integer(int64) function known_extent(p,e,dim) result(n)
        type(parser_t),intent(in)::p
        type(expr_t),intent(in)::e
        integer,intent(in),optional::dim
        integer(int64)::other
        integer::j
        n=-1_int64
        select case(e%kind)
        case(ex_variable,ex_constructor)
            if(e%rank>0) n=e%extent
            if(present(dim).and.e%rank>=2) n=e%dims(dim)
        case(ex_unary,ex_binary)
            n=known_extent(p,p%prog%expressions(e%left),dim)
            if(e%kind==ex_binary) then
                other=known_extent(p,p%prog%expressions(e%right),dim)
                if(n== -2_int64.or.other== -2_int64) then
                    n=-2_int64
                else if(n>=0.and.other>=0.and.n/=other) then
                    n=-2_int64
                else if(n<0) then
                    n=other
                end if
            end if
        case(ex_call,ex_user_call)
            if(e%kind==ex_user_call) then
                if(e%symbol<1.or.e%symbol>p%prog%np)return
                if(.not.p%prog%procedures(e%symbol)%is_elemental) return
            end if
            if(e%op=='storage_size'.or.e%op=='size'.or.e%op=='kind'.or.e%op=='new_line'.or.e%op=='len'.or.e%op=='allocated'.or.e%op=='associated'.or. &
               (e%kind==ex_call.and.is_numeric_model_inquiry(e%op))) return
            if(is_array_transform(e%op)) then
                if(e%rank>0) n=e%extent
                if(present(dim).and.e%rank>=2) n=e%dims(dim)
                return
            end if
            if(.not.allocated(e%args)) return
            do j=1,size(e%args)
                if(e%args(j)==0) cycle
                other=known_extent(p,p%prog%expressions(e%args(j)),dim)
                if(n== -2_int64.or.other== -2_int64) then
                    n=-2_int64; return
                else if(n>=0.and.other>=0.and.n/=other) then
                    n=-2_int64; return
                else if(n<0) then
                    n=other
                end if
            end do
        end select
    end function
    subroutine merge_shape(p,e,operand)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        integer,intent(in)::operand
        if(p%diag%code/=0) return
        if(known_extent(p,e)== -2_int64.or.known_extent(p,e,1)== -2_int64.or. &
           known_extent(p,e,2)== -2_int64.or.known_extent(p,e,3)== -2_int64) then
            call error(p,'Array expression shapes do not conform'); return
        end if
        associate(child=>p%prog%expressions(operand))
        if(child%rank==0) return
        if(e%rank>0) then
            if(e%rank/=child%rank) then
                call error(p,'Array expression ranks do not conform'); return
            end if
            if(e%rank>=2) then
                if(any(e%dims>=0.and.child%dims>=0.and.e%dims/=child%dims)) then
                    call error(p,'Array expression shapes do not conform'); return
                end if
                where(e%dims<0.or.child%dims<0) e%dims=-1_int64
            end if
            if(e%extent>=0.and.child%extent>=0.and.e%extent/=child%extent) then
                call error(p,'Array expression shapes do not conform'); return
            end if
            if(e%extent<0.or.child%extent<0) then
                e%extent=-1_int64; return
            end if
        end if
        e%rank=child%rank
        e%extent=child%extent; e%dims=child%dims
        end associate
    end subroutine
    subroutine character_intrinsic_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::kv
        integer::n,j,last_data,kind_arg
        n=size(e%args);kind_arg=0;last_data=n
        if(is_character_search_intrinsic(e%op)) then
            if(n<2.or.n>4.or.e%intrinsic_mask<3.or.e%intrinsic_mask>15) then
                call error(p,'Character search requires STRING, SUBSTRING/SET and optional BACK/KIND');return
            end if
            if(iand(e%intrinsic_mask,3)/=3.or.popcnt(e%intrinsic_mask)/=n) then
                call error(p,'Invalid character search argument association');return
            end if
            if(btest(e%intrinsic_mask,3)) then
                kind_arg=e%args(n);last_data=n-1
            end if
        else if(e%op=='len_trim') then
            if(n<1.or.n>2) then
                call error(p,'LEN_TRIM requires STRING and optional KIND');return
            end if
            if(n==2) kind_arg=e%args(2)
            last_data=1
        else
            if(n/=1) then
                call error(p,'ADJUSTL/ADJUSTR require one STRING argument');return
            end if
        end if
        do j=1,last_data
            if(is_character_search_intrinsic(e%op).and.j==3) then
                if(p%prog%expressions(e%args(j))%typ/=ty_logical) then
                    call error(p,'Character search BACK must be LOGICAL');return
                end if
            else if(p%prog%expressions(e%args(j))%typ/=ty_character) then
                call error(p,'Character intrinsic STRING/SUBSTRING/SET must be CHARACTER');return
            end if
            call merge_shape(p,e,e%args(j))
            if(p%diag%code/=0) return
        end do
        e%typ=ty_integer;e%real_kind=4
        if(kind_arg/=0) then
            if(p%prog%expressions(kind_arg)%typ/=ty_integer.or.p%prog%expressions(kind_arg)%rank/=0) then
                call error(p,'Character intrinsic KIND must be a scalar INTEGER constant');return
            end if
            call require_constant(p,kind_arg,'Character intrinsic KIND must be constant')
            call evaluate_constant(p%prog,kind_arg,kv,p%diag)
            if(p%diag%code/=0) return
            if(kv%i/=4.and.kv%i/=8) then
                call error(p,'Character intrinsic supports INTEGER kinds 4 and 8');return
            end if
            e%real_kind=int(kv%i)
        end if
        if(e%op=='adjustl'.or.e%op=='adjustr') then
            e%typ=ty_character;e%character_len=p%prog%expressions(e%args(1))%character_len
        end if
    end subroutine
    subroutine reject_optional_dim(p,index)
        type(parser_t),intent(inout)::p
        integer,intent(in)::index
        integer::symbol
        if(p%diag%code/=0) return
        associate(arg=>p%prog%expressions(index))
        if(arg%kind/=ex_variable.or.arg%parenthesized) return
        symbol=arg%symbol
        if(symbol<1.or.symbol>p%prog%ns) return
        if(p%prog%symbols(symbol)%is_optional) &
            call error(p,'DIM must not be a direct OPTIONAL dummy')
        end associate
    end subroutine
    subroutine unpack_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        if(size(e%args)/=3)then
            call error(p,'UNPACK requires VECTOR, MASK, and FIELD');return
        end if
        associate(v=>p%prog%expressions(e%args(1)),m=>p%prog%expressions(e%args(2)))
        e%typ=v%typ;e%real_kind=v%real_kind;e%rank=m%rank;e%character_len=v%character_len
        e%extent=-1_int64;e%dims=merge(-1_int64,0_int64,e%rank>1)
        end associate
        if(.not.valid_unpack_descriptor(p%prog,e,p%prog%ne+1)) &
            call error(p,'UNPACK requires intrinsic VECTOR, LOGICAL array MASK, and same-type conforming or scalar FIELD')
    end subroutine

    subroutine pack_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(expr_t)::a,m,v,shape
        if(size(e%args)<2.or.size(e%args)>3) then
            call error(p,'PACK requires ARRAY, MASK and optional VECTOR');return
        end if
        a=p%prog%expressions(e%args(1));m=p%prog%expressions(e%args(2))
        if(is_derived_type(a%typ))then
            e%scope=p%scope;e%lexical_block=p%lexical_block
            e%typ=a%typ;e%real_kind=a%real_kind;e%character_len=a%character_len
            e%rank=1;e%extent=-1_int64;e%dims=0_int64
            if(.not.valid_record_pack_descriptor(p%prog,e,p%prog%ne+1)) &
                call error(p,'Record PACK requires a whole private flat rank-one vector and checked scalar, vector or elemental LOGICAL mask')
            return
        end if
        if(a%rank<1.or.a%rank>2.or.a%typ<ty_integer.or.a%typ>ty_character) then
            call error(p,'PACK ARRAY must be a rank-one/rank-two intrinsic array');return
        end if
        if(a%typ==ty_character.and.(a%real_kind/=4.or.a%character_len< -1.or.a%character_len>65536)) then
            call error(p,'PACK requires default CHARACTER kind and a supported fixed or runtime length');return
        end if
        if(m%typ/=ty_logical) then
            call error(p,'PACK MASK must be LOGICAL');return
        end if
        shape=a
        call merge_shape(p,shape,e%args(2))
        if(p%diag%code/=0) return
        if(size(e%args)==3) then
            v=p%prog%expressions(e%args(3))
            if(v%rank/=1.or.v%typ/=a%typ.or.v%real_kind/=a%real_kind) then
                call error(p,'PACK VECTOR must be rank one with ARRAY type and kind');return
            end if
            if(v%typ==ty_character.and.(v%character_len< -1.or.v%character_len>65536))then
                call error(p,'PACK VECTOR CHARACTER length is outside supported range');return
            end if
            if(a%typ==ty_character.and.a%character_len>=0.and.v%character_len>=0.and. &
               v%character_len/=a%character_len) then
                call error(p,'PACK VECTOR and ARRAY CHARACTER lengths must match');return
            end if
        end if
        e%typ=a%typ;e%real_kind=a%real_kind;e%character_len=a%character_len
        e%rank=1;e%extent=-1_int64;e%dims=0_int64
    end subroutine
    subroutine spread_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::v
        integer::j,a
        if(size(e%args)/=3.or.e%intrinsic_mask/=0)then
            call error(p,'SPREAD requires SOURCE, DIM and NCOPIES');return
        end if
        associate(src=>p%prog%expressions(e%args(1)))
        if(src%rank<0.or.src%rank>1.or.src%typ<ty_integer.or.src%typ>ty_logical.or. &
           (src%real_kind/=4.and.src%real_kind/=8).or.(src%typ==ty_logical.and.src%real_kind/=4))then
            call error(p,'SPREAD supports scalar/rank-one INTEGER, REAL or LOGICAL SOURCE');return
        end if
        e%typ=src%typ;e%real_kind=src%real_kind;e%rank=src%rank+1
        e%extent=-1_int64;e%dims=0_int64
        if(e%rank==2)e%dims=-1_int64
        end associate
        do j=2,3
            a=e%args(j)
            associate(control=>p%prog%expressions(a))
            if(control%typ/=ty_integer.or.control%rank/=0.or. &
               (control%real_kind/=4.and.control%real_kind/=8))then
                call error(p,'SPREAD DIM and NCOPIES must be scalar INTEGER kind 4 or 8');return
            end if
            end associate
            call reject_optional_dim(p,a)
            if(p%diag%code/=0)return
        end do
        a=e%args(2)
        if(bound_constant_expression(p%prog,a,0))then
            call evaluate_constant(p%prog,a,v,p%diag)
            if(p%diag%code/=0)return
            if(v%i<1.or.v%i>e%rank)call error(p,'SPREAD DIM is outside result rank')
        end if
    end subroutine
    subroutine reshape_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        integer::n,a,b,j
        n=size(e%args)
        if(n<2.or.n>4.or.e%intrinsic_mask<3.or.e%intrinsic_mask>15) then
            call error(p,'RESHAPE requires SOURCE, SHAPE and optional PAD, ORDER');return
        end if
        if(iand(e%intrinsic_mask,3)/=3.or.popcnt(e%intrinsic_mask)/=n) then
            call error(p,'Invalid RESHAPE argument association');return
        end if
        a=e%args(1);b=e%args(2)
        associate(src=>p%prog%expressions(a),sh=>p%prog%expressions(b))
        if(src%rank<1.or.src%rank>3.or.src%typ<ty_integer.or.src%typ>ty_complex) then
            call error(p,'RESHAPE SOURCE must be a rank-one, rank-two or rank-three intrinsic array');return
        end if
        if(sh%rank/=1.or.sh%typ/=ty_integer.or.sh%extent<1.or.sh%extent>3) then
            call error(p,'RESHAPE SHAPE must be an INTEGER vector of known size 1, 2 or 3');return
        end if
        e%typ=src%typ;e%real_kind=src%real_kind;e%character_len=src%character_len
        if(src%typ==ty_character.and.src%character_len<0) then
            call error(p,'RESHAPE CHARACTER SOURCE requires a fixed length');return
        end if
        e%rank=int(sh%extent);e%extent=-1_int64
        if(e%rank>=2) e%dims=-1_int64
        if(btest(e%intrinsic_mask,2)) then
            b=e%args(3)
            associate(pad=>p%prog%expressions(b))
            if(pad%rank<1.or.pad%rank>3.or.pad%typ/=src%typ.or.pad%real_kind/=src%real_kind) then
                call error(p,'RESHAPE PAD must be an array matching SOURCE type and kind');return
            end if
            if(src%typ==ty_character.and.pad%character_len/=src%character_len) then
                call error(p,'RESHAPE PAD and SOURCE CHARACTER lengths must match');return
            end if
            end associate
        end if
        if(btest(e%intrinsic_mask,3)) then
            b=e%args(n)
            if(p%prog%expressions(b)%rank/=1.or.p%prog%expressions(b)%typ/=ty_integer) then
                call error(p,'RESHAPE ORDER must be an INTEGER vector');return
            end if
            if(p%prog%expressions(b)%extent>=0.and.p%prog%expressions(b)%extent/=e%rank) then
                call error(p,'RESHAPE ORDER size must match result rank');return
            end if
        end if
        end associate
        do j=3,n
            b=e%args(j)
            if(p%prog%expressions(b)%kind/=ex_variable) cycle
            if(p%prog%expressions(b)%parenthesized) cycle
            a=p%prog%expressions(b)%symbol
            if(p%prog%symbols(a)%is_optional) then
                call error(p,'RESHAPE direct OPTIONAL PAD or ORDER is unsupported');return
            end if
        end do
    end subroutine
    subroutine location_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(expr_t)::a,b,shape
        type(value_t)::kv
        integer::j,k,slot,s,off
        off=merge(1,0,e%op=='findloc')
        if(size(e%args)<1+off.or.size(e%args)>5+off.or.e%intrinsic_mask<1.or.e%intrinsic_mask>2**(5+off)-1) then
            call error(p,'Location intrinsic require ARRAY and optional DIM, MASK, KIND, BACK');return
        end if
        if(iand(e%intrinsic_mask,2**(1+off)-1)/=2**(1+off)-1.or.popcnt(e%intrinsic_mask)/=size(e%args)) then
            call error(p,'Invalid Location intrinsic argument association');return
        end if
        a=p%prog%expressions(e%args(1))
        if(a%rank<1.or.a%rank>2.or.a%typ<ty_integer.or.a%typ>merge(ty_character,ty_real,off==1)) then
            call error(p,'Location intrinsic ARRAY must be a supported rank-one/rank-two array');return
        end if
        if(off==1) then
            b=p%prog%expressions(e%args(2))
            if(b%rank/=0.or.b%typ/=a%typ) then
                call error(p,'FINDLOC VALUE must be scalar with the same intrinsic type as ARRAY');return
            end if
        end if
        e%typ=ty_integer;e%real_kind=4;e%rank=1;e%extent=int(a%rank,int64)
        if(btest(e%intrinsic_mask,1+off)) then
            e%rank=a%rank-1;e%extent=0_int64
            if(e%rank>0) e%extent=-1_int64
        end if
        j=1+off
        do slot=2,5
            if(.not.btest(e%intrinsic_mask,slot-1+off)) cycle
            j=j+1;k=e%args(j);b=p%prog%expressions(k)
            if(b%kind==ex_variable.and..not.b%parenthesized) then
                s=b%symbol
                if(p%prog%symbols(s)%is_optional) then
                    call error(p,'Location intrinsic direct OPTIONAL arguments are unsupported');return
                end if
            end if
            select case(slot)
            case(2,4)
                if(b%typ/=ty_integer.or.b%rank/=0) then
                    call error(p,'Location intrinsic DIM/KIND must be scalar INTEGER');return
                end if
                if(slot==4) then
                    call require_constant(p,k,'Location intrinsic KIND must be constant')
                    call evaluate_constant(p%prog,k,kv,p%diag)
                    if(p%diag%code/=0) return
                    if(kv%i/=4.and.kv%i/=8) then
                        call error(p,'Location intrinsic support INTEGER result kinds 4 and 8');return
                    end if
                    e%real_kind=int(kv%i)
                end if
            case(3)
                if(b%typ/=ty_logical) then
                    call error(p,'Location intrinsic MASK must be LOGICAL');return
                end if
                shape=a;call merge_shape(p,shape,k)
            case(5)
                if(b%typ/=ty_logical.or.b%rank/=0) then
                    call error(p,'Location intrinsic BACK must be scalar LOGICAL');return
                end if
            end select
            if(p%diag%code/=0) return
        end do
    end subroutine
    subroutine shape_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::kv
        integer::n,a,b
        n=size(e%args)
        if(n<1.or.n>2) then
            call error(p,'SHAPE requires SOURCE and optional KIND');return
        end if
        a=e%args(1)
        if(p%prog%expressions(a)%rank<0.or.p%prog%expressions(a)%rank>3.or. &
           p%prog%expressions(a)%typ<ty_integer.or.p%prog%expressions(a)%typ>ty_complex) then
            call error(p,'SHAPE supports intrinsic scalar and rank-one/two/three SOURCE');return
        end if
        e%typ=ty_integer;e%real_kind=4;e%rank=1
        e%extent=int(p%prog%expressions(a)%rank,int64);e%dims=0_int64
        if(n==2) then
            b=e%args(2)
            if(p%prog%expressions(b)%rank/=0.or.p%prog%expressions(b)%typ/=ty_integer) then
                call error(p,'SHAPE KIND must be scalar INTEGER constant');return
            end if
            call require_constant(p,b,'SHAPE KIND must be constant')
            call evaluate_constant(p%prog,b,kv,p%diag)
            if(p%diag%code/=0) return
            if(kv%i/=4.and.kv%i/=8) then
                call error(p,'SHAPE supports INTEGER kinds 4 and 8');return
            end if
            e%real_kind=int(kv%i)
        end if
    end subroutine
    subroutine eoshift_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::v
        integer::a,b,d,n,j
        n=size(e%args)
        if(n<2.or.n>4.or.e%intrinsic_mask<3.or.e%intrinsic_mask>15) then
            call error(p,'EOSHIFT requires ARRAY, SHIFT and optional BOUNDARY/DIM');return
        end if
        if(iand(e%intrinsic_mask,3)/=3.or.popcnt(e%intrinsic_mask)/=n) then
            call error(p,'EOSHIFT argument slots differ');return
        end if
        a=e%args(1);b=e%args(2)
        associate(x=>p%prog%expressions(a),shift=>p%prog%expressions(b))
        if(x%rank<1.or.x%rank>2.or.x%typ<ty_integer.or.x%typ>ty_character.or. &
           (x%real_kind/=4.and.x%real_kind/=8).or. &
           ((x%typ==ty_character.or.x%typ==ty_logical).and.x%real_kind/=4)) then
            call error(p,'EOSHIFT supports intrinsic rank-one/rank-two ARRAY');return
        end if
        if(x%typ==ty_character.and.(x%character_len<0.or.x%character_len>65536)) then
            call error(p,'EOSHIFT CHARACTER ARRAY requires fixed length up to 65536');return
        end if
        if(shift%typ/=ty_integer.or.(shift%real_kind/=4.and.shift%real_kind/=8).or. &
           shift%rank<0.or.shift%rank>x%rank-1) then
            call error(p,'EOSHIFT SHIFT must be scalar INTEGER or rank-one INTEGER for a matrix');return
        end if
        if(btest(e%intrinsic_mask,2)) then
            associate(boundary=>p%prog%expressions(e%args(3)))
            if(boundary%typ/=x%typ.or.boundary%real_kind/=x%real_kind.or. &
               boundary%rank<0.or.boundary%rank>x%rank-1.or.boundary%character_len/=x%character_len) then
                call error(p,'EOSHIFT BOUNDARY type, kind, length or rank differs from ARRAY');return
            end if
            end associate
        end if
        d=1
        if(btest(e%intrinsic_mask,3)) then
            b=e%args(n)
            if(p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0.or. &
               (p%prog%expressions(b)%real_kind/=4.and.p%prog%expressions(b)%real_kind/=8)) then
                call error(p,'EOSHIFT DIM must be scalar INTEGER kind 4 or 8');return
            end if
            call reject_optional_dim(p,b)
            if(p%diag%code/=0)return
            d=0
            if(bound_constant_expression(p%prog,b,0)) then
                call evaluate_constant(p%prog,b,v,p%diag)
                if(p%diag%code/=0)return
                if(v%i<1.or.v%i>x%rank) then
                    call error(p,'EOSHIFT DIM is outside ARRAY rank');return
                end if
                d=int(v%i)
            end if
        end if
        if(d>0) then
            do j=2,2+merge(1,0,btest(e%intrinsic_mask,2))
                b=e%args(j)
                if(p%prog%expressions(b)%rank/=1)cycle
                if(x%dims(3-d)>=0.and.p%prog%expressions(b)%extent>=0.and. &
                   x%dims(3-d)/=p%prog%expressions(b)%extent) then
                    call error(p,'EOSHIFT SHIFT/BOUNDARY shape must match ARRAY with DIM removed');return
                end if
            end do
        end if
        e%typ=x%typ;e%real_kind=x%real_kind;e%character_len=x%character_len
        e%rank=x%rank;e%extent=x%extent;e%dims=x%dims
        end associate
    end subroutine
    subroutine cshift_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::v
        integer::a,b,d,n
        n=size(e%args)
        if(n<2.or.n>3) then
            call error(p,'CSHIFT requires ARRAY, SHIFT and optional DIM');return
        end if
        if(e%intrinsic_mask/=2**n-1) then
            call error(p,'CSHIFT requires ARRAY, SHIFT and optional DIM');return
        end if
        a=e%args(1);b=e%args(2)
        associate(x=>p%prog%expressions(a),shift=>p%prog%expressions(b))
        if(x%rank<1.or.x%rank>2.or.x%typ<ty_integer.or.x%typ>ty_character) then
            call error(p,'CSHIFT supports intrinsic rank-one/rank-two ARRAY');return
        end if
        if(x%typ==ty_character.and.x%character_len<0) then
            call error(p,'CSHIFT CHARACTER ARRAY requires fixed length');return
        end if
        if(shift%typ/=ty_integer.or.(shift%real_kind/=4.and.shift%real_kind/=8).or. &
           shift%rank<0.or.shift%rank>x%rank-1) then
            call error(p,'CSHIFT SHIFT must be scalar INTEGER or rank-one INTEGER for a matrix');return
        end if
        d=1
        if(n==3) then
            associate(dim=>p%prog%expressions(e%args(3)))
            if(dim%typ/=ty_integer.or.dim%rank/=0.or.(dim%real_kind/=4.and.dim%real_kind/=8)) then
                call error(p,'CSHIFT DIM must be scalar INTEGER kind 4 or 8');return
            end if
            end associate
            call reject_optional_dim(p,e%args(3))
            if(p%diag%code/=0) return
            d=0
            if(bound_constant_expression(p%prog,e%args(3),0)) then
                call evaluate_constant(p%prog,e%args(3),v,p%diag)
                if(p%diag%code/=0) return
                if(v%i<1.or.v%i>x%rank) then
                    call error(p,'CSHIFT DIM is outside ARRAY rank');return
                end if
                d=int(v%i)
            end if
        end if
        if(d>0.and.shift%rank==1) then
            if(x%dims(3-d)>=0.and.shift%extent>=0.and.x%dims(3-d)/=shift%extent) then
                call error(p,'CSHIFT SHIFT shape must match ARRAY with DIM removed');return
            end if
        end if
        e%typ=x%typ;e%real_kind=x%real_kind;e%character_len=x%character_len
        e%rank=x%rank;e%extent=x%extent;e%dims=x%dims
        end associate
    end subroutine
    logical function preliminary_record_matrix_size_bound(p,e) result(ok)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(in)::e
        integer::s,target,base,axis
        ok=.false.;target=p%bound_declaration_symbol
        if(target<1.or.target>p%prog%ns.or.p%scope<1.or.p%lexical_block/=0.or.p%new_record_matrix_size_bound)return
        associate(v=>p%prog%symbols(target))
        if(v%scope/=p%scope.or.v%is_dummy.or.v%is_parameter.or.v%is_allocatable.or. &
           v%typ<ty_integer.or.v%typ>ty_complex)return
        end associate
        if(.not.allocated(e%args))return
        if(size(e%args)/=2)return
        base=e%args(1);axis=e%args(2)
        associate(x=>p%prog%expressions(base))
        if(x%kind/=ex_variable.or.x%parenthesized.or.x%scope/=p%scope.or.x%lexical_block/=0.or. &
           x%rank/=2.or..not.is_derived_type(x%typ))return
        s=x%symbol
        end associate
        if(s<1.or.s>=target)return
        if(.not.valid_assumed_shape_record_dummy(p%prog,s,require_membership=.false.))return
        if(p%prog%symbols(s)%scope/=p%scope.or.p%prog%symbols(s)%rank/=2)return
        associate(a=>p%prog%expressions(axis))
        if(a%kind/=ex_literal.or.a%parenthesized.or.a%typ/=ty_integer.or.a%real_kind/=4.or.a%rank/=0.or. &
           a%value%tag/=ty_integer)return
        ok=a%value%i==1_int64.or.a%value%i==2_int64
        end associate
        if(ok)p%new_record_matrix_size_bound=.true.
    end function

    logical function preliminary_mixed_record_size_bound(p,e) result(ok)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(in)::e
        integer::s,target,base
        ok=.false.;target=p%bound_declaration_symbol
        if(target<1.or.target>p%prog%ns.or.p%scope<1.or.p%lexical_block/=0.or.p%new_mixed_record_size_bound)return
        associate(v=>p%prog%symbols(target))
        if(v%scope/=p%scope.or.v%is_dummy.or.v%is_parameter.or.v%is_allocatable.or.v%typ/=ty_real.or.v%real_kind/=8)return
        end associate
        if(.not.allocated(e%args))return
        if(size(e%args)/=1)return
        base=e%args(1)
        if(base<1.or.base>p%prog%ne)return
        associate(x=>p%prog%expressions(base))
        if(x%kind/=ex_variable.or.x%parenthesized.or.x%scope/=p%scope.or.x%lexical_block/=0.or. &
           x%rank/=1.or..not.is_derived_type(x%typ))return
        s=x%symbol
        end associate
        if(s<1.or.s>=target)return
        if(.not.valid_mixed_record_inout_dummy(p%prog,s,require_membership=.false.))return
        if(p%prog%symbols(s)%scope/=p%scope)return
        ok=.true.;p%new_mixed_record_size_bound=.true.
    end function

    logical function whole_derived_array_inquiry(p,a) result(ok)
        type(parser_t),intent(in)::p
        integer,intent(in)::a
        integer::sym
        ok=.false.
        associate(x=>p%prog%expressions(a))
        if(.not.is_derived_type(x%typ).or.x%kind/=ex_variable.or.x%parenthesized)return
        if(x%rank==2)then
            ok=valid_flat_record_matrix_descriptor(p%prog,a)
            return
        end if
        if(x%rank/=1)return
        sym=x%symbol
        end associate
        if(sym<1.or.sym>p%prog%ns)return
        ok=p%prog%symbols(sym)%is_allocatable.or.valid_assumed_shape_record_dummy(p%prog,sym).or. &
            valid_intrinsic_owning_writable_ref(p%prog,a).or. &
            valid_explicit_flat_record_input(p%prog,sym).or. &
            valid_mixed_record_inout_dummy(p%prog,sym).or.valid_series_explicit_out_ref(p%prog,a).or. &
            valid_optional_flat_record_out_dummy(p%prog,sym).or.valid_required_plain_record_vector_out_dummy(p%prog,sym).or. &
            valid_local_flat_record_storage(p%prog,sym,p%scope).or.valid_owned_record_pointer_symbol(p%prog,sym,p%scope).or. &
            valid_local_fixed_mixed_record_vector(p%prog,sym,p%scope).or. &
            valid_explicit_record_result_shape(p%prog,sym,p%scope)
    end function
    subroutine bounds_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::v
        integer::a,b,n,r
        n=size(e%args)
        if(n<1.or.n>3.or.e%intrinsic_mask<1.or.e%intrinsic_mask>7)then
            call error(p,'LBOUND/UBOUND requires ARRAY and optional DIM/KIND');return
        end if
        if(.not.btest(e%intrinsic_mask,0).or.popcnt(e%intrinsic_mask)/=n)then
            call error(p,'Invalid LBOUND/UBOUND argument slots');return
        end if
        a=e%args(1);r=p%prog%expressions(a)%rank
        if(p%prog%expressions(a)%kind==ex_variable.and.is_derived_type(p%prog%expressions(a)%typ))then
            if(valid_assumed_shape_record_dummy(p%prog,p%prog%expressions(a)%symbol).or. &
               valid_intrinsic_owning_writable_dummy(p%prog,p%prog%expressions(a)%symbol).or. &
               valid_series_explicit_out_ref(p%prog,a).or. &
               valid_mixed_record_inout_dummy(p%prog,p%prog%expressions(a)%symbol).or. &
               valid_optional_flat_record_out_dummy(p%prog,p%prog%expressions(a)%symbol).or. &
               valid_required_plain_record_vector_out_dummy(p%prog,p%prog%expressions(a)%symbol).or. &
               valid_local_automatic_flat_record_vector(p%prog,p%prog%expressions(a)%symbol,p%scope).or. &
               valid_owned_record_pointer_symbol(p%prog,p%prog%expressions(a)%symbol,p%scope).or. &
               valid_local_fixed_mixed_record_vector(p%prog,p%prog%expressions(a)%symbol,p%scope).or. &
               valid_explicit_record_result_shape(p%prog,p%prog%expressions(a)%symbol,p%scope).or. &
               valid_flat_record_matrix_descriptor(p%prog,a))then
                if(n/=2.or.e%intrinsic_mask/=3)then
                    call error(p,'Record dummy, explicit-shape RESULT or record matrix LBOUND/UBOUND requires explicit DIM and no KIND');return
                end if
            end if
        end if
        if(p%prog%expressions(a)%kind==ex_component.and.is_derived_type(p%prog%expressions(a)%typ))then
            if(valid_element_owned_array(p%prog,a))then
                call error(p,'Element-owned record arrays do not yet support LBOUND/UBOUND; use SIZE');return
            end if
            if(n/=2.or.e%intrinsic_mask/=3.or.r/=1.or.p%prog%expressions(a)%parenthesized.or. &
               .not.valid_component_array_expression(p%prog,a))then
                call error(p,'Record-array component LBOUND/UBOUND requires explicit DIM and no KIND');return
            end if
        else if((r<1.or.r>3.or.p%prog%expressions(a)%typ<ty_integer.or.p%prog%expressions(a)%typ>ty_complex).and. &
           .not.whole_derived_array_inquiry(p,a))then
            call error(p,'LBOUND/UBOUND requires intrinsic ARRAY of rank one through three');return
        end if
        e%typ=ty_integer;e%real_kind=4;e%rank=1;e%extent=int(r,int64);e%dims=0_int64
        if(btest(e%intrinsic_mask,1))then
            b=e%args(2)
            if(p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0.or. &
               (p%prog%expressions(b)%real_kind/=4.and.p%prog%expressions(b)%real_kind/=8))then
                call error(p,'LBOUND/UBOUND DIM must be scalar INTEGER kind 4 or 8');return
            end if
            call reject_optional_dim(p,b)
            if(p%diag%code/=0)return
            if(bound_constant_expression(p%prog,b,0))then
                call evaluate_constant(p%prog,b,v,p%diag)
                if(p%diag%code/=0)return
                if(v%i<1.or.v%i>r)then
                    call error(p,'LBOUND/UBOUND DIM outside ARRAY rank');return
                end if
            end if
            e%rank=0;e%extent=0_int64
        end if
        if(btest(e%intrinsic_mask,2))then
            b=e%args(n)
            if(p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0.or. &
               (p%prog%expressions(b)%real_kind/=4.and.p%prog%expressions(b)%real_kind/=8))then
                call error(p,'LBOUND/UBOUND KIND must be scalar INTEGER constant');return
            end if
            call require_constant(p,b,'LBOUND/UBOUND KIND must be constant')
            call evaluate_constant(p%prog,b,v,p%diag)
            if(p%diag%code/=0)return
            if(v%i/=4.and.v%i/=8)then
                call error(p,'LBOUND/UBOUND supports INTEGER kinds 4 and 8');return
            end if
            e%real_kind=int(v%i)
        end if
    end subroutine
    subroutine matrix_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::v
        integer::a,b,n,r
        n=size(e%args)
        if(n<1.or.n>2.or.(e%op=='transpose'.and.n/=1))then
            call error(p,'TRANSPOSE requires MATRIX; NORM2 requires X and optional DIM');return
        end if
        a=e%args(1);r=p%prog%expressions(a)%rank
        if((p%prog%expressions(a)%real_kind/=4.and.p%prog%expressions(a)%real_kind/=8).or. &
           (p%prog%expressions(a)%typ/=ty_real.and.p%prog%expressions(a)%typ/=ty_integer.and.p%prog%expressions(a)%typ/=ty_complex))then
            call error(p,'TRANSPOSE/NORM2 requires supported numeric array kind 4 or 8');return
        end if
        if(e%op=='transpose')then
            if(r/=2)then
                call error(p,'TRANSPOSE requires rank-two INTEGER or REAL MATRIX');return
            end if
            if(p%prog%expressions(a)%kind==ex_component)then
                if(.not.valid_component_transpose_source(p%prog,a,p%scope))then
                    call error(p,'TRANSPOSE component requires a supported scalar owner and rank-two INTEGER or REAL array');return
                end if
            end if
            e%rank=2
        else
            if(r<1.or.r>3.or.p%prog%expressions(a)%typ/=ty_real)then
                call error(p,'NORM2 requires REAL array X of rank one through three');return
            end if
            e%rank=0
            if(n==2)then
                b=e%args(2)
                if(p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0.or. &
                   (p%prog%expressions(b)%real_kind/=4.and.p%prog%expressions(b)%real_kind/=8))then
                    call error(p,'NORM2 DIM must be scalar INTEGER kind 4 or 8');return
                end if
                call reject_optional_dim(p,b)
                if(p%diag%code/=0)return
                if(bound_constant_expression(p%prog,b,0))then
                    call evaluate_constant(p%prog,b,v,p%diag)
                    if(p%diag%code/=0)return
                    if(v%i<1.or.v%i>r)then
                        call error(p,'NORM2 DIM is outside ARRAY rank');return
                    end if
                end if
                e%rank=r-1
            end if
        end if
        e%typ=p%prog%expressions(a)%typ;e%real_kind=p%prog%expressions(a)%real_kind
        e%extent=0_int64;e%dims=0_int64
        if(e%rank>0)e%extent=-1_int64
        if(e%rank>=2)e%dims=-1_int64
    end subroutine
    subroutine array_call_type(p,e,name)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        character(*),intent(in)::name
        type(expr_t)::a,b,m,shape
        type(value_t)::kv
        integer::n,mask,dim
        if(is_bounds_inquiry(name))then
            call bounds_call_type(p,e)
            return
        end if
        if(name=='transpose'.or.name=='norm2')then
            call matrix_call_type(p,e)
            return
        end if
        if(name=='eoshift') then
            call eoshift_call_type(p,e)
            return
        end if
        if(name=='cshift') then
            call cshift_call_type(p,e)
            return
        end if
        if(name=='shape') then
            call shape_call_type(p,e)
            return
        end if
        if(is_location_reduction(name)) then
            call location_call_type(p,e)
            return
        end if
        if(name=='unpack')then
            call unpack_call_type(p,e)
            return
        end if
        if(name=='pack') then
            call pack_call_type(p,e)
            return
        end if
        n=size(e%args)
        if(n<1.or.n>3) then
            call error(p,'Invalid array intrinsic argument count'); return
        end if
        a=p%prog%expressions(e%args(1))
        if(a%rank<1.or.a%rank>merge(3,2,name=='count'.or.name=='sum'.or.name=='product'.or.name=='maxval'.or.name=='minval'.or.name=='any'.or.name=='all')) then
            if(name=='count')then
                call error(p,'COUNT requires a rank-one, rank-two or rank-three MASK')
            else if(name=='any'.or.name=='all')then
                call error(p,'ANY/ALL requires a rank-one, rank-two or rank-three MASK')
            else if(name=='product')then
                call error(p,'PRODUCT requires a rank-one, rank-two or rank-three ARRAY')
            else if(name=='sum')then
                call error(p,'SUM requires a rank-one, rank-two or rank-three ARRAY')
            else if(name=='maxval'.or.name=='minval')then
                call error(p,'MAXVAL/MINVAL requires a rank-one, rank-two or rank-three ARRAY')
            else
                call error(p,'Array intrinsic requires a rank-one or rank-two array')
            end if
            return
        end if
        e%typ=a%typ; e%real_kind=a%real_kind
        if(is_logical_reduction(name)) then
            if(a%typ/=ty_logical.or.a%real_kind/=4.or.e%intrinsic_mask<1.or.e%intrinsic_mask>7) then
                call error(p,'Logical reduction requires LOGICAL array MASK');return
            end if
            if(.not.btest(e%intrinsic_mask,0).or.popcnt(e%intrinsic_mask)/=n.or. &
               (name/='count'.and.btest(e%intrinsic_mask,2))) then
                call error(p,'Invalid logical reduction argument association');return
            end if
            e%real_kind=4
            if(name=='count') e%typ=ty_integer
            if(btest(e%intrinsic_mask,1)) then
                b=p%prog%expressions(e%args(2))
                if(b%typ/=ty_integer.or.b%rank/=0) then
                    call error(p,'Logical reduction DIM must be scalar INTEGER');return
                end if
                call reject_optional_dim(p,e%args(2))
                if(p%diag%code/=0) return
                e%rank=a%rank-1
            end if
            if(btest(e%intrinsic_mask,2)) then
                b=p%prog%expressions(e%args(n))
                if(b%typ/=ty_integer.or.b%rank/=0) then
                    call error(p,'COUNT KIND must be scalar INTEGER constant');return
                end if
                call require_constant(p,e%args(n),'COUNT KIND must be constant')
                call evaluate_constant(p%prog,e%args(n),kv,p%diag)
                if(p%diag%code/=0) return
                if(kv%i/=4.and.kv%i/=8) then
                    call error(p,'COUNT supports INTEGER kinds 4 and 8');return
                end if
                e%real_kind=int(kv%i)
            end if
        else if(is_array_reduction(name)) then
            if(is_bit_reduction(name).and.a%typ/=ty_integer)then
                call error(p,'Bit reduction ARRAY must be INTEGER');return
            end if
            if(.not.numeric(a%typ).or.a%typ==ty_complex) then
                call error(p,'Reduction ARRAY must be INTEGER or REAL'); return
            end if
            mask=0;dim=0
            if(n>=2) then
                b=p%prog%expressions(e%args(2))
                if(b%typ==ty_integer) then
                    dim=2
                    if(b%rank/=0) then
                        call error(p,'Reduction DIM must be a scalar INTEGER'); return
                    end if
                    call reject_optional_dim(p,e%args(2))
                    if(p%diag%code/=0) return
                else if(b%typ==ty_logical.and.n==2) then
                    mask=2
                else
                    call error(p,'Reduction requires scalar INTEGER DIM or LOGICAL MASK'); return
                end if
            end if
            if(n==3) mask=3
            if(mask/=0) then
                m=p%prog%expressions(e%args(mask))
                if(m%typ/=ty_logical) then
                    call error(p,'Reduction MASK must be LOGICAL'); return
                end if
                shape=a
                call merge_shape(p,shape,e%args(mask))
                if(p%diag%code/=0) return
            end if
            if(dim/=0) e%rank=a%rank-1
        else
            if(n/=2) then
                call error(p,'DOT_PRODUCT/MATMUL require two arrays'); return
            end if
            b=p%prog%expressions(e%args(2))
            if(b%rank<1.or.b%rank>2) then
                call error(p,'DOT_PRODUCT/MATMUL require array arguments'); return
            end if
            if(a%typ==ty_logical.and.b%typ==ty_logical) then
                e%typ=ty_logical
            else if(numeric(a%typ).and.numeric(b%typ)) then
                e%typ=ty_integer; e%real_kind=4
                if(a%typ==ty_integer.and.b%typ==ty_integer) &
                    e%real_kind=max(a%real_kind,b%real_kind)
                if(a%typ==ty_real) then
                    e%typ=ty_real; e%real_kind=a%real_kind
                end if
                if(b%typ==ty_real) then
                    e%typ=ty_real; e%real_kind=max(e%real_kind,b%real_kind)
                end if
                if(a%typ==ty_complex.or.b%typ==ty_complex) then
                    e%typ=ty_complex;e%real_kind=4
                    if(a%typ==ty_real.or.a%typ==ty_complex)e%real_kind=a%real_kind
                    if(b%typ==ty_real.or.b%typ==ty_complex)e%real_kind=max(e%real_kind,b%real_kind)
                end if
            else
                call error(p,'DOT_PRODUCT/MATMUL require numeric arrays or two LOGICAL arrays'); return
            end if
            if(name=='dot_product') then
                if(a%rank/=1.or.b%rank/=1) then
                    call error(p,'DOT_PRODUCT requires rank-one arrays'); return
                end if
                if(a%extent>=0.and.b%extent>=0.and.a%extent/=b%extent) then
                    call error(p,'DOT_PRODUCT vector sizes do not conform'); return
                end if
            else
                if(a%rank==1.and.b%rank==1) then
                    call error(p,'MATMUL requires at least one rank-two array'); return
                end if
                e%rank=a%rank+b%rank-2
            end if
        end if
        ! Runtime DIM and sections may change extents. Keep conservative shape
        ! caches; the adapter derives the same contract independently.
        if(e%rank>0) e%extent=-1_int64
        if(e%rank>=2) e%dims=-1_int64
    end subroutine
    subroutine repeat_call_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::count
        type(diagnostic_t)::fold_diag
        integer::a,b,n
        if(size(e%args)/=2) then
            call error(p,'REPEAT requires STRING and NCOPIES');return
        end if
        a=e%args(1);b=e%args(2)
        if(p%prog%expressions(a)%typ/=ty_character.or.p%prog%expressions(a)%rank/=0.or. &
           p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0) then
            call error(p,'REPEAT requires scalar CHARACTER STRING and scalar INTEGER NCOPIES');return
        end if
        e%typ=ty_character;e%real_kind=4;e%rank=0;e%extent=0_int64;e%dims=0_int64;e%character_len=-1
        if(.not.bound_constant_expression(p%prog,b,0)) return
        call evaluate_constant(p%prog,b,count,fold_diag)
        if(fold_diag%code/=0) return
        if(count%i<0) then
            call error(p,'REPEAT NCOPIES must be nonnegative');return
        end if
        n=p%prog%expressions(a)%character_len
        if(count%i==0) then
            e%character_len=0
        else if(n>=0) then
            if(n>0) then
                if(count%i>65536_int64/int(n,int64)) then
                    call error(p,'REPEAT CHARACTER length limit exceeded (65536)');return
                end if
            end if
            e%character_len=int(int(n,int64)*count%i)
        end if
    end subroutine
    ! Keep numeric-model inquiries within KIND's existing intrinsic-expression
    ! boundary, but reject component operands during checking, before output.
    logical function model_argument_has_component(p,index) result(found)
        type(parser_t),intent(in)::p
        integer,intent(in)::index
        integer,allocatable::marks(:)
        allocate(marks(p%prog%ne),source=0)
        found=model_argument_component_tree(p,index,marks,0)
    end function
    recursive logical function model_argument_component_tree(p,index,marks,depth) result(found)
        type(parser_t),intent(in)::p
        integer,intent(in)::index,depth
        integer,intent(inout)::marks(:)
        integer::j,children(10)
        found=.true.
        if(index<1.or.index>p%prog%ne.or.depth>512) return
        if(marks(index)==1) return
        if(marks(index)==2) then
            found=.false.;return
        end if
        marks(index)=1
        associate(x=>p%prog%expressions(index))
        if(x%kind==ex_component) return
        children=[x%left,x%right,x%stride,x%left2,x%right2,x%stride2,x%left3,x%right3,x%stride3,x%third]
        do j=1,size(children)
            if(children(j)==0) cycle
            if(model_argument_component_tree(p,children(j),marks,depth+1)) return
        end do
        if(allocated(x%args)) then
            do j=1,size(x%args)
                if(x%args(j)==0) cycle
                if(model_argument_component_tree(p,x%args(j),marks,depth+1)) return
            end do
        end if
        end associate
        marks(index)=2;found=.false.
    end function
    subroutine model_decomposition_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::kv
        integer::n,a,b
        n=size(e%args)
        if(((e%op=='set_exponent'.or.e%op=='scale').and.n/=2).or.((e%op=='iachar'.or.e%op=='ichar').and.(n<1.or.n>2)).or. &
           ((e%op=='fraction'.or.e%op=='exponent').and.n/=1)) then
            call error(p,'Invalid argument count for '//trim(e%op));return
        end if
        a=e%args(1)
        e%typ=ty_real;e%real_kind=p%prog%expressions(a)%real_kind
        if((e%op=='iachar'.or.e%op=='ichar')) then
            if(p%prog%expressions(a)%typ/=ty_character.or.p%prog%expressions(a)%real_kind/=4) then
                call error(p,'IACHAR requires default CHARACTER C');return
            end if
            if(p%prog%expressions(a)%character_len>=0.and.p%prog%expressions(a)%character_len/=1) then
                call error(p,'IACHAR C must have length one');return
            end if
            e%typ=ty_integer;e%real_kind=4
            if(n==2) then
                b=e%args(2)
                if(p%prog%expressions(b)%typ/=ty_integer.or.p%prog%expressions(b)%rank/=0) then
                    call error(p,'IACHAR KIND must be scalar INTEGER constant');return
                end if
                call require_constant(p,b,'IACHAR KIND must be constant')
                call evaluate_constant(p%prog,b,kv,p%diag)
                if(p%diag%code/=0)return
                if(kv%i/=4.and.kv%i/=8) then
                    call error(p,'IACHAR supports INTEGER kinds 4 and 8');return
                end if
                e%real_kind=int(kv%i)
            end if
        else
            if(p%prog%expressions(a)%typ/=ty_real.or.(e%real_kind/=4.and.e%real_kind/=8)) then
                call error(p,'Model decomposition requires REAL kind 4 or 8 X');return
            end if
            if(e%op=='exponent') then
                e%typ=ty_integer;e%real_kind=4
            end if
            if(e%op=='set_exponent'.or.e%op=='scale') then
                b=e%args(2)
                if(p%prog%expressions(b)%typ/=ty_integer.or. &
                   (p%prog%expressions(b)%real_kind/=4.and.p%prog%expressions(b)%real_kind/=8)) then
                    call error(p,trim(e%op)//' I must be INTEGER kind 4 or 8');return
                end if
            end if
        end if
        call merge_shape(p,e,a)
        if(e%op=='set_exponent'.or.e%op=='scale')call merge_shape(p,e,e%args(2))
    end subroutine
    subroutine complex_constructor_type(p,e)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        type(value_t)::kv
        integer::n,i,last_data,ki
        n=size(e%args)
        if(e%intrinsic_mask<1.or.e%intrinsic_mask>7.or. &
           .not.btest(e%intrinsic_mask,0).or.popcnt(e%intrinsic_mask)/=n)then
            call error(p,'CMPLX requires X and optional Y,KIND');return
        end if
        e%typ=ty_complex;e%real_kind=4
        last_data=n;ki=0
        if(btest(e%intrinsic_mask,2))then
            ki=e%args(n);last_data=n-1
        end if
        if(last_data<1.or.last_data>2)then
            call error(p,'CMPLX requires X and optional Y');return
        end if
        do i=1,last_data
            if(.not.numeric(p%prog%expressions(e%args(i))%typ))then
                call error(p,'CMPLX requires numeric X and real/integer Y');return
            end if
            if(last_data==2.and.p%prog%expressions(e%args(i))%typ==ty_complex)then
                call error(p,'CMPLX with Y requires INTEGER or REAL X,Y');return
            end if
            call merge_shape(p,e,e%args(i))
        end do
        if(ki/=0)then
            if(p%prog%expressions(ki)%typ/=ty_integer.or.p%prog%expressions(ki)%rank/=0)then
                call error(p,'CMPLX KIND must be scalar INTEGER constant');return
            end if
            call require_constant(p,ki,'CMPLX KIND must be constant')
            call evaluate_constant(p%prog,ki,kv,p%diag)
            if(p%diag%code/=0)return
            if(kv%i/=4.and.kv%i/=8)then
                call error(p,'CMPLX supports kinds 4 and 8');return
            end if
            e%real_kind=int(kv%i)
        end if
    end subroutine
    subroutine call_type(p,e,name)
        type(parser_t),intent(inout)::p
        type(expr_t),intent(inout)::e
        character(*),intent(in)::name
        type(value_t)::kv
        type(diagnostic_t)::fold_diag
        character(:),allocatable::display_name
        integer::n,i,t,j
        if(p%diag%code/=0) return
        n=size(e%args)
        if(name=='float')then
            if(n/=1)then
                call error(p,'FLOAT requires one default INTEGER argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_integer.or.p%prog%expressions(i)%real_kind/=4)then
                call error(p,'FLOAT requires one default INTEGER argument');return
            end if
            e%op='real';e%typ=ty_real;e%real_kind=4
            call merge_shape(p,e,i)
            return
        end if
        if(name=='command_argument_count')then
            if(n/=0)then
                call error(p,'COMMAND_ARGUMENT_COUNT takes no arguments');return
            end if
            if(p%scope<0)then
                call error(p,'COMMAND_ARGUMENT_COUNT is not a constant expression');return
            end if
            if(p%scope>0)then
                if(p%prog%procedures(p%scope)%is_pure.or.p%prog%procedures(p%scope)%is_simple.or. &
                   p%prog%procedures(p%scope)%is_elemental)then
                    call error(p,'COMMAND_ARGUMENT_COUNT is unsupported in PURE, SIMPLE or ELEMENTAL procedures');return
                end if
            end if
            e%typ=ty_integer;e%real_kind=4;return
        end if
        if(name=='cmplx') then
            call complex_constructor_type(p,e)
            return
        end if
        if(name=='aimag'.or.name=='conjg') then
            if(n/=1) then
                call error(p,'AIMAG/CONJG require one COMPLEX Z argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_complex) then
                call error(p,'AIMAG/CONJG require COMPLEX Z');return
            end if
            e%typ=ty_complex
            if(name=='aimag') e%typ=ty_real
            e%real_kind=p%prog%expressions(i)%real_kind
            call merge_shape(p,e,i)
            return
        end if
        if(n>=1) then
            if(p%prog%expressions(e%args(1))%typ==ty_complex) then
                select case(name)
                case('exp','log','sqrt','sin','cos','tan','sinh','cosh','tanh','asin','acos','atan','asinh','acosh','atanh')
                    if(n/=1) then
                        call error(p,'COMPLEX intrinsic overload requires one argument');return
                    end if
                    e%typ=ty_complex;e%real_kind=p%prog%expressions(e%args(1))%real_kind
                    call merge_shape(p,e,e%args(1))
                    return
                end select
            end if
        end if
        display_name=name
        if(name=='int') display_name='INT'
        if(name=='real') display_name='REAL'
        if(name=='associated') then
            if(n<1.or.n>2) then
                call error(p,'ASSOCIATED requires POINTER and optional TARGET');return
            end if
            i=e%args(1);t=p%prog%expressions(i)%symbol
            if(p%prog%expressions(i)%kind/=ex_variable.or.p%prog%expressions(i)%parenthesized.or.t<1) then
                call error(p,'ASSOCIATED requires a whole POINTER');return
            end if
            if(.not.p%prog%symbols(t)%is_pointer) then
                call error(p,'ASSOCIATED requires POINTER attribute');return
            end if
            if(n==2.and.valid_owned_record_pointer_symbol(p%prog,t,p%scope))then
                call error(p,'Owned record POINTER requires one-argument ASSOCIATED');return
            end if
            if(n==2.and.p%prog%symbols(t)%rank==2)then
                associate(target=>p%prog%expressions(e%args(2)))
                if(.not.valid_main_numeric_pointer_owner(p%prog,t).or.target%symbol/=t.or. &
                   target%kind/=ex_variable.or.target%rank/=2.or.target%parenthesized)then
                    call error(p,'Rank-two owned POINTER only supports ASSOCIATED with itself as TARGET');return
                end if
                end associate
            else if(n==2) then
                i=e%args(2)
                associate(target=>p%prog%expressions(i))
                if(target%parenthesized.or.(target%kind/=ex_variable.and.target%kind/=ex_section).or. &
                   target%rank/=1.or.target%symbol<1) then
                    call error(p,'ASSOCIATED TARGET requires a rank-one target designator');return
                end if
                if(target%typ/=p%prog%symbols(t)%typ.or.target%real_kind/=p%prog%symbols(t)%real_kind) then
                    call error(p,'ASSOCIATED POINTER and TARGET require matching type and kind');return
                end if
                associate(sym=>p%prog%symbols(target%symbol))
                if(sym%is_pointer) then
                    if(target%kind/=ex_variable) then
                        call error(p,'ASSOCIATED pointer TARGET requires a whole variable');return
                    end if
                else if(.not.sym%is_target.or.sym%is_allocatable.or.sym%scope<0.or.sym%rank>2.or. &
                        (sym%is_automatic.and..not.local_automatic_pointer_target(p,t,target%symbol,p%scope))) then
                    call error(p,'ASSOCIATED requires nonallocatable rank-one/two TARGET storage');return
                end if
                end associate
                end associate
            end if
            e%typ=ty_logical;e%rank=0;e%real_kind=4;e%extent=0_int64;return
        end if
        if(name=='allocated') then
            if(n/=1) then
                call error(p,'ALLOCATED requires one allocatable array');return
            end if
            i=e%args(1);t=p%prog%expressions(i)%symbol
            if(p%prog%expressions(i)%kind==ex_component.and.p%prog%expressions(i)%rank>0.and. &
               .not.p%prog%expressions(i)%parenthesized)then
                block
                    integer::owner_type
                    owner_type=p%prog%expressions(p%prog%expressions(i)%left)%typ-ty_derived_base
                    if(.not.p%prog%derived_types(owner_type)%component_allocatable(t))then
                        call error(p,'ALLOCATED requires an ALLOCATABLE array');return
                    end if
                end block
                e%typ=ty_logical;e%rank=0;e%real_kind=4;e%extent=0_int64;return
            end if
            if(p%prog%expressions(i)%kind/=ex_variable.or.p%prog%expressions(i)%parenthesized.or.t==0) then
                call error(p,'ALLOCATED requires a whole allocatable array name');return
            end if
            if(.not.p%prog%symbols(t)%is_allocatable) then
                call error(p,'ALLOCATED requires an ALLOCATABLE array');return
            end if
            e%typ=ty_logical;e%rank=0;e%real_kind=4;e%extent=0_int64;return
        end if
        if(name=='present') then
            if(n/=1) then
                call error(p,'PRESENT requires one optional dummy argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%kind/=ex_variable.or.p%prog%expressions(i)%parenthesized) then
                call error(p,'PRESENT argument must be an optional dummy name');return
            end if
            t=p%prog%expressions(i)%symbol
            if(.not.p%prog%symbols(t)%is_dummy.or..not.p%prog%symbols(t)%is_optional.or. &
               (p%prog%symbols(t)%scope/=p%scope.and..not.valid_host_optional_matrix_ref(p%prog,i,p%scope))) then
                call error(p,'PRESENT argument must be a local or supported lexical-host optional dummy name');return
            end if
            e%typ=ty_logical;e%real_kind=4;e%rank=0;e%extent=0_int64
            return
        end if
        if(name=='selected_real_kind') then
            if(n>3.or.e%intrinsic_mask<0.or.e%intrinsic_mask>7) then
                call error(p,'Invalid SELECTED_REAL_KIND arguments');return
            end if
            if(popcnt(e%intrinsic_mask)/=n) then
                call error(p,'Invalid SELECTED_REAL_KIND argument association');return
            end if
            do i=1,n
                if(p%prog%expressions(e%args(i))%typ/=ty_integer.or.p%prog%expressions(e%args(i))%rank/=0) then
                    call error(p,'SELECTED_REAL_KIND arguments must be scalar INTEGER');return
                end if
            end do
            e%typ=ty_integer;e%real_kind=4;e%rank=0;e%extent=0_int64
            return
        end if
        if(name=='merge') then
            if(n/=3) then
                call error(p,'MERGE requires TSOURCE, FSOURCE and MASK');return
            end if
            t=p%prog%expressions(e%args(1))%typ
            e%typ=t;e%real_kind=p%prog%expressions(e%args(1))%real_kind
            if(is_derived_type(t))then
                e%scope=p%scope;e%lexical_block=p%lexical_block
                if(.not.valid_flat_scalar_record_merge(p%prog,e,p%prog%ne+1)) &
                    call error(p,'Derived MERGE requires matching private flat scalar records and a scalar LOGICAL mask')
                return
            end if
            if(t<ty_integer.or.t>ty_character.or.p%prog%expressions(e%args(2))%typ/=t.or. &
               p%prog%expressions(e%args(2))%real_kind/=e%real_kind.or. &
               p%prog%expressions(e%args(3))%typ/=ty_logical) then
                call error(p,'MERGE requires matching intrinsic source types/kinds and LOGICAL MASK');return
            end if
            if(t==ty_character) then
                e%character_len=p%prog%expressions(e%args(1))%character_len
                if(e%character_len>=0.and.p%prog%expressions(e%args(2))%character_len>=0.and. &
                   e%character_len/=p%prog%expressions(e%args(2))%character_len) then
                    call error(p,'MERGE CHARACTER source lengths must match');return
                end if
            end if
            do i=1,n
                call merge_shape(p,e,e%args(i))
            end do
            return
        end if
        if(is_bit_intrinsic(name)) then
            i=2
            if(name=='dshiftl'.or.name=='dshiftr'.or.name=='ibits')i=3
            if(name=='not'.or.name=='bit_size'.or.(name=='leadz'.or.name=='trailz'.or.name=='popcnt'.or.name=='poppar'))i=1
            if(name=='maskl'.or.name=='maskr')then
                if(n<1.or.n>2)then
                    call error(p,'MASKL/MASKR accept I and optional KIND');return
                end if
            else if(name=='ishftc')then
                if(n<2.or.n>3)then
                    call error(p,'ISHFTC accepts I, SHIFT and optional SIZE');return
                end if
            else if(n/=i)then
                call error(p,'Bit intrinsic argument count differs');return
            end if
            e%typ=ty_integer;e%real_kind=p%prog%expressions(e%args(1))%real_kind
            if((name=='leadz'.or.name=='trailz'.or.name=='popcnt'.or.name=='poppar'))e%real_kind=4
            if(name=='maskl'.or.name=='maskr')then
                e%real_kind=4
                if(n==2)then
                    i=e%args(2)
                    if(p%prog%expressions(i)%typ/=ty_integer.or.p%prog%expressions(i)%rank/=0)then
                        call error(p,'MASKL/MASKR KIND must be scalar INTEGER constant');return
                    end if
                    call require_constant(p,i,'MASKL/MASKR KIND must be constant')
                    call evaluate_constant(p%prog,i,kv,p%diag)
                    if(p%diag%code/=0)return
                    if(kv%tag/=ty_integer.or.(kv%i/=4.and.kv%i/=8))then
                        call error(p,'MASKL/MASKR support result kinds 4 and 8');return
                    end if
                    e%real_kind=int(kv%i)
                end if
            end if
            if(name=='btest'.or.is_bit_compare(name))then
                e%typ=ty_logical;e%real_kind=4
            end if
            do j=1,n
                i=e%args(j)
                if(p%prog%expressions(i)%typ/=ty_integer.or. &
                   (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8))then
                    call error(p,'Bit intrinsics require INTEGER kind 4 or 8');return
                end if
                if(.not.is_bit_compare(name).and..not.is_bit_field(name).and.name/='btest'.and.(name/='leadz'.and.name/='trailz'.and.name/='popcnt'.and.name/='poppar').and.name/='maskl'.and.name/='maskr'.and.(name/='shiftr'.and.name/='shiftl'.and.name/='shifta').and.name/='ishft'.and.name/='ishftc'.and..not.((name=='dshiftl'.or.name=='dshiftr').and.j==3).and.p%prog%expressions(i)%real_kind/=e%real_kind)then
                    call error(p,'Bit intrinsic operands require the same INTEGER kind');return
                end if
                if(model_argument_has_component(p,i))then
                    call error(p,'Bit intrinsic component operands are unsupported');return
                end if
                if(name/='bit_size'.and.(j==1.or.(name/='maskl'.and.name/='maskr')))call merge_shape(p,e,i)
            end do
            return
        end if
        if(is_lexical_intrinsic(name)) then
            if(n/=2) then
                call error(p,'Lexical comparison requires STRING_A and STRING_B');return
            end if
            e%typ=ty_logical;e%real_kind=4
            do j=1,2
                i=e%args(j)
                if(p%prog%expressions(i)%typ/=ty_character.or.p%prog%expressions(i)%real_kind/=4) then
                    call error(p,'Lexical comparison requires default CHARACTER operands');return
                end if
                call merge_shape(p,e,i)
            end do
            return
        end if
        if(is_character_intrinsic(name)) then
            call character_intrinsic_type(p,e)
            return
        end if
        if(name=='fraction'.or.name=='exponent'.or.name=='set_exponent'.or.name=='scale'.or.(name=='iachar'.or.name=='ichar')) then
            call model_decomposition_type(p,e)
            return
        end if
        if(name=='char'.or.name=='achar') then
            if(n<1.or.n>2) then
                call error(p,'CHAR/ACHAR require I and optional KIND');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_integer) then
                call error(p,'CHAR/ACHAR I must be INTEGER');return
            end if
            if(n==2) then
                i=e%args(2)
                if(p%prog%expressions(i)%typ/=ty_integer.or.p%prog%expressions(i)%rank/=0) then
                    call error(p,'CHAR/ACHAR KIND must be a scalar INTEGER constant');return
                end if
                call require_constant(p,i,'CHAR/ACHAR KIND must be constant')
                call evaluate_constant(p%prog,i,kv,p%diag)
                if(p%diag%code/=0) return
                if(kv%i/=1) then
                    call error(p,'CHAR/ACHAR support default CHARACTER kind 1 only');return
                end if
            end if
            e%typ=ty_character;e%real_kind=4;e%character_len=1
            call merge_shape(p,e,e%args(1))
            return
        end if
        if(name=='storage_size') then
            if(n<1.or.n>2)then
                call error(p,'STORAGE_SIZE requires A and optional KIND');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ<ty_integer.or.p%prog%expressions(i)%typ>ty_character)then
                call error(p,'STORAGE_SIZE requires a supported intrinsic type');return
            end if
            e%typ=ty_integer;e%real_kind=4;e%rank=0;e%extent=0;e%dims=0
            if(n==2)then
                if(p%prog%expressions(e%args(2))%typ/=ty_integer.or.p%prog%expressions(e%args(2))%rank/=0)then
                    call error(p,'STORAGE_SIZE KIND must be scalar INTEGER');return
                end if
                call require_constant(p,e%args(2),'STORAGE_SIZE KIND must be constant')
                if(p%diag%code/=0)return
                call evaluate_constant(p%prog,e%args(2),kv,p%diag)
                if(p%diag%code/=0)return
                if(kv%tag/=ty_integer.or.(kv%i/=4.and.kv%i/=8))then
                    call error(p,'STORAGE_SIZE KIND must be 4 or 8');return
                end if
                e%real_kind=int(kv%i)
            end if
            return
        end if
        if(name=='len') then
            if(n/=1) then
                call error(p,'LEN requires one STRING argument; KIND is unsupported');return
            end if
            if(p%prog%expressions(e%args(1))%typ/=ty_character) then
                call error(p,'LEN requires CHARACTER');return
            end if
            e%typ=ty_integer;e%rank=0;e%extent=0_int64;e%real_kind=4
            return
        end if
        if(name=='repeat') then
            call repeat_call_type(p,e)
            return
        end if
        if(name=='trim') then
            if(n/=1) then
                call error(p,'TRIM requires one STRING argument');return
            end if
            if(p%prog%expressions(e%args(1))%typ/=ty_character.or.p%prog%expressions(e%args(1))%rank/=0) then
                call error(p,'TRIM requires scalar CHARACTER');return
            end if
            e%typ=ty_character
            ! Constant TRIM has a known length. Preserve it so constructors,
            ! concatenation and empty array expressions can infer element LEN
            ! without requiring a nonexistent first element. A nonconstant
            ! operand keeps the existing runtime-dependent length marker.
            call evaluate_constant(p%prog,e%args(1),kv,fold_diag)
            if(fold_diag%code==0.and.allocated(kv%s)) e%character_len=len_trim(kv%s)
            return
        end if
        if(name=='aint'.or.name=='anint'.or.name=='asinh'.or.name=='acosh') then
            if(n<1.or.n>2.or.((name=='asinh'.or.name=='acosh').and.n/=1)) then
                call error(p,'AINT/ANINT require A and optional KIND; ASINH/ACOSH require X');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_real.or. &
               (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                call error(p,'Real rounding/inverse hyperbolic requires REAL kind 4 or 8');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(i)%real_kind
            call merge_shape(p,e,i)
            if(n==2) then
                i=e%args(2)
                if(p%prog%expressions(i)%typ/=ty_integer.or.p%prog%expressions(i)%rank/=0) then
                    call error(p,'AINT/ANINT KIND must be scalar INTEGER constant');return
                end if
                call require_constant(p,i,'AINT/ANINT KIND must be constant')
                call evaluate_constant(p%prog,i,kv,p%diag)
                if(p%diag%code/=0)return
                if(kv%i/=4.and.kv%i/=8) then
                    call error(p,'AINT/ANINT support result kinds 4 and 8');return
                end if
                e%real_kind=int(kv%i)
            end if
            return
        end if
        if(is_erf_bessel(name)) then
            j=1
            if(name=='bessel_jn'.or.name=='bessel_yn') j=2
            if(n/=j) then
                call error(p,'ERF/Bessel requires X, or N and X for elemental JN/YN');return
            end if
            i=e%args(j)
            if(p%prog%expressions(i)%typ/=ty_real.or. &
               (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                call error(p,'ERF/Bessel X requires REAL kind 4 or 8');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(i)%real_kind
            if(j==2) then
                i=e%args(1)
                if(p%prog%expressions(i)%typ/=ty_integer.or. &
                   (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                    call error(p,'Bessel N requires INTEGER kind 4 or 8');return
                end if
            end if
            do i=1,n
                call merge_shape(p,e,e%args(i))
            end do
            return
        end if
        if(name=='dprod'.or.name=='tand') then
            j=1
            if(name=='dprod') j=2
            if(n/=j) then
                call error(p,'DPROD requires X,Y; TAND requires X');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(e%args(1))%real_kind
            if(name=='dprod') e%real_kind=8
            do j=1,n
                i=e%args(j)
                if(p%prog%expressions(i)%typ/=ty_real.or. &
                   (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                    call error(p,'DPROD/TAND require REAL arguments');return
                end if
                if(name=='dprod'.and.p%prog%expressions(i)%real_kind/=4) then
                    call error(p,'DPROD requires default REAL kind 4 operands');return
                end if
                call merge_shape(p,e,i)
            end do
            return
        end if
        if(name=='asin'.or.name=='atan'.or.name=='atan2'.or.is_pi_atan(name).or.is_degree_atan(name)) then
            if(n<1.or.n>2.or.(name=='asin'.and.n/=1).or.((name=='atan2'.or.name=='atan2pi'.or.name=='atan2d').and.n/=2)) then
                call error(p,'ASIN requires X; ATAN requires X or Y,X; ATAN2 requires Y,X');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(e%args(1))%real_kind
            do j=1,n
                i=e%args(j)
                if(p%prog%expressions(i)%typ/=ty_real.or. &
                   (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8).or. &
                   p%prog%expressions(i)%real_kind/=e%real_kind) then
                    call error(p,'ASIN/ATAN/ATAN2 require matching REAL kind 4 or 8 operands');return
                end if
                call merge_shape(p,e,i)
            end do
            return
        end if
        if(name=='new_line') then
            if(n/=1) then
                call error(p,'NEW_LINE requires one CHARACTER A argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_character.or.p%prog%expressions(i)%real_kind/=4) then
                call error(p,'NEW_LINE requires default CHARACTER A');return
            end if
            if(.not.exponent_inquiry_operand_supported(p%prog,i)) then
                call error(p,'NEW_LINE subobject operands are unsupported');return
            end if
            e%typ=ty_character;e%real_kind=4;e%character_len=1
            e%rank=0;e%extent=0_int64;e%dims=0_int64;return
        end if
        if(is_degree_trig(name).or.is_pi_inverse(name).or.is_pi_direct(name).or.name=='acos'.or.name=='rrspacing') then
            if(n/=1) then
                call error(p,'Unary real intrinsic requires one REAL X argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_real.or. &
               (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                call error(p,'Unary real intrinsic requires REAL kind 4 or 8');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(i)%real_kind
            call merge_shape(p,e,i)
            return
        end if
        if(name=='erfc_scaled') then
            if(n/=1) then
                call error(p,'ERFC_SCALED requires one REAL X argument');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_real.or. &
               (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                call error(p,'ERFC_SCALED requires REAL kind 4 or 8');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(i)%real_kind
            call merge_shape(p,e,i)
            return
        end if
        if(name=='isnan') then
            if(n/=1) then
                call error(p,'ISNAN requires one REAL X argument (GNU extension)');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_real.or. &
               (p%prog%expressions(i)%real_kind/=4.and.p%prog%expressions(i)%real_kind/=8)) then
                call error(p,'ISNAN requires REAL kind 4 or 8 (GNU extension)');return
            end if
            e%typ=ty_logical;e%real_kind=4
            call merge_shape(p,e,i)
            return
        end if
        if(name=='spacing'.or.name=='nearest') then
            i=1
            if(name=='nearest') i=2
            if(n/=i) then
                call error(p,'SPACING/NEAREST argument count differs');return
            end if
            e%typ=ty_real;e%real_kind=p%prog%expressions(e%args(1))%real_kind
            do i=1,n
                if(p%prog%expressions(e%args(i))%typ/=ty_real.or. &
                   (p%prog%expressions(e%args(i))%real_kind/=4.and.p%prog%expressions(e%args(i))%real_kind/=8)) then
                    call error(p,'SPACING/NEAREST requires REAL kind 4 or 8 arguments');return
                end if
                call merge_shape(p,e,e%args(i))
            end do
            return
        end if
        if(is_numeric_model_inquiry(name)) then
            if(n/=1) then
                call error(p,'Numeric model inquiry requires one X argument');return
            end if
            i=e%args(1)
            if(name=='minexponent'.or.name=='maxexponent') then
                if(.not.exponent_inquiry_operand_supported(p%prog,i)) then
                    call error(p,'MINEXPONENT/MAXEXPONENT subobject operands are unsupported');return
                end if
            end if
            if(model_argument_has_component(p,i)) then
                call error(p,'Numeric model inquiry component operands are unsupported');return
            end if
            t=p%prog%expressions(i)%typ
            if(is_decimal_model_inquiry(name))then
                if(.not.exponent_inquiry_operand_supported(p%prog,i))then
                    call error(p,'PRECISION/RANGE subobject operands are unsupported');return
                end if
                if(.not.decimal_model_type_allowed(name,t))then
                    if(name=='precision')then
                        call error(p,'PRECISION requires REAL or COMPLEX X')
                    else
                        call error(p,'RANGE requires INTEGER, REAL or COMPLEX X')
                    end if
                    return
                end if
            end if
            if((name=='minexponent'.or.name=='maxexponent').and.t/=ty_real) then
                call error(p,'MINEXPONENT/MAXEXPONENT requires REAL X');return
            end if
            if((name=='epsilon'.or.name=='tiny').and.t/=ty_real) then
                call error(p,'EPSILON/TINY requires REAL X');return
            end if
            if(t/=ty_real.and.t/=ty_integer.and..not.is_decimal_model_inquiry(name)) then
                call error(p,'HUGE/RADIX requires INTEGER or REAL X');return
            end if
            e%typ=t;e%real_kind=p%prog%expressions(i)%real_kind
            if(e%real_kind/=4.and.e%real_kind/=8) then
                call error(p,'Numeric model inquiry supports kinds 4 and 8');return
            end if
            if(name=='digits'.or.name=='radix'.or.name=='minexponent'.or.name=='maxexponent'.or.is_decimal_model_inquiry(name)) then
                e%typ=ty_integer;e%real_kind=4
            end if
            e%rank=0;e%extent=0_int64;e%dims=0_int64
            return
        end if
        if(name=='kind') then
            if(n/=1) then
                call error(p,'KIND requires one X argument');return
            end if
            e%typ=ty_integer;e%rank=0;e%extent=0_int64;e%real_kind=4
            return
        end if
        if(name=='spread') then
            call spread_call_type(p,e)
            return
        end if
        if(name=='reshape') then
            call reshape_call_type(p,e)
            return
        end if
        if(is_array_transform(name)) then
            call array_call_type(p,e,name)
            return
        end if
        if(name=='size') then
            if(n<1.or.n>2.or.(name/='size'.and.n/=2)) then
                call error(p,'Array inquiry requires ARRAY and DIM (DIM optional for SIZE)'); return
            end if
            if(p%prog%expressions(e%args(1))%rank==0) then
                call error(p,'Array inquiry requires an array'); return
            end if
            i=e%args(1)
            if(is_derived_type(p%prog%expressions(i)%typ))then
                if(p%prog%expressions(i)%kind==ex_component)then
                    if(p%prog%expressions(i)%parenthesized.or..not.valid_component_array_expression(p%prog,i))then
                        call error(p,'SIZE requires a whole allocatable record-array component');return
                    end if
                else if(.not.whole_derived_array_inquiry(p,i).and..not.valid_readonly_owned_view_ref(p%prog,i))then
                    if(.not.preliminary_record_matrix_size_bound(p,e))then
                        if(.not.preliminary_mixed_record_size_bound(p,e))then
                            call error(p,'SIZE of derived array requires a whole rank-one allocatable or required assumed-shape record dummy')
                            return
                        end if
                    end if
                end if
            end if
            if(n==2) then
                if(p%prog%expressions(e%args(2))%rank/=0.or.p%prog%expressions(e%args(2))%typ/=ty_integer) &
                    call error(p,'Array inquiry DIM must be a scalar INTEGER')
                if(name/='size') call reject_optional_dim(p,e%args(2))
            end if
            e%typ=ty_integer; e%rank=0; e%extent=0_int64
            return
        end if
        if(name=='selected_char_kind')then
            if(n/=1)then
                call error(p,'SELECTED_CHAR_KIND requires one NAME');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_character.or.p%prog%expressions(i)%real_kind/=4.or. &
               p%prog%expressions(i)%rank/=0)then
                call error(p,'SELECTED_CHAR_KIND requires scalar default CHARACTER');return
            end if
            e%typ=ty_integer;e%real_kind=4;e%rank=0;e%extent=0;e%dims=0
            return
        end if
        if(name=='logical')then
            if(n<1.or.n>2)then
                call error(p,'LOGICAL requires L and optional KIND');return
            end if
            i=e%args(1)
            if(p%prog%expressions(i)%typ/=ty_logical.or.p%prog%expressions(i)%real_kind/=4)then
                call error(p,'LOGICAL L must have supported logical kind');return
            end if
            if(n==2)then
                j=e%args(2)
                if(p%prog%expressions(j)%typ/=ty_integer.or.p%prog%expressions(j)%rank/=0)then
                    call error(p,'LOGICAL KIND must be scalar INTEGER constant');return
                end if
                call require_constant(p,j,'LOGICAL KIND must be constant')
                call evaluate_constant(p%prog,j,kv,p%diag)
                if(p%diag%code/=0)return
                if(kv%i/=4)then
                    call error(p,'LOGICAL supports kind 4');return
                end if
            end if
            e%typ=ty_logical;e%real_kind=4
            call merge_shape(p,e,i)
            return
        end if
        select case(name)
        case('abs','dble','exp','log','log10','atanh','gamma','log_gamma','sqrt','erfc','sinh','cosh','tanh','sin','cos','tan','selected_int_kind')
            if(n/=1) then
                call error(p,'Intrinsic requires one argument: '//name); return
            end if
        case('real','int','nint','floor','ceiling')
            if(n<1.or.n>2) then
                call error(p,display_name//' requires one or two arguments'); return
            end if
        case('dim','sign')
            if(n/=2) then
                call error(p,'Intrinsic requires two arguments: '//name); return
            end if
        case('mod','modulo')
            if(n/=2) then
                call error(p,'MOD requires two arguments'); return
            end if
        case('min','max')
            if(n<2) then
                call error(p,'MIN/MAX require at least two arguments'); return
            end if
        case default
            call error(p,'Unsupported procedure or array reference: '//name); return
        end select
        t=p%prog%expressions(e%args(1))%typ
        e%real_kind=p%prog%expressions(e%args(1))%real_kind
        if((name=='min'.or.name=='max').and.t==ty_character) then
            e%typ=ty_character;e%real_kind=4;e%character_len=0
            do j=1,n
                i=e%args(j)
                if(p%prog%expressions(i)%typ/=ty_character.or.p%prog%expressions(i)%real_kind/=4) then
                    call error(p,'MIN/MAX require matching default CHARACTER arguments');return
                end if
                if(p%prog%expressions(i)%character_len< -1.or.p%prog%expressions(i)%character_len>65536) then
                    call error(p,'MIN/MAX CHARACTER length limit exceeded (65536)');return
                end if
                if(e%character_len<0.or.p%prog%expressions(i)%character_len<0) then
                    e%character_len=-1
                else
                    e%character_len=max(e%character_len,p%prog%expressions(i)%character_len)
                end if
                call merge_shape(p,e,i)
            end do
            return
        end if
        if(name=='exp'.or.name=='log'.or.name=='log10'.or.name=='sqrt'.or.name=='erfc'.or. &
           name=='sinh'.or.name=='cosh'.or.name=='tanh'.or. &
           name=='sin'.or.name=='cos'.or.name=='tan'.or.name=='atanh'.or.name=='gamma'.or.name=='log_gamma') then
            if(t/=ty_real) call error(p,'Transcendental intrinsic requires REAL argument')
        end if
        if(t==ty_complex.and.(name=='mod'.or.name=='modulo'.or.name=='min'.or.name=='max'.or. &
           name=='dim'.or.name=='sign')) then
            call error(p,'Intrinsic requires INTEGER or REAL arguments');return
        end if
        if(name=='nint'.or.name=='floor'.or.name=='ceiling') then
            if(t/=ty_real) then
                call error(p,'Rounding intrinsic requires REAL argument');return
            end if
        end if
        do i=1,n
            call merge_shape(p,e,e%args(i))
            if(.not.numeric(p%prog%expressions(e%args(i))%typ)) then
                call error(p,'Intrinsic requires numeric arguments'); return
            end if
            if(name=='mod'.or.name=='modulo'.or.name=='min'.or.name=='max'.or.name=='dim'.or.name=='sign') then
                if(p%prog%expressions(e%args(i))%typ/=t.or. &
                    ((t==ty_real.or.t==ty_integer).and.p%prog%expressions(e%args(i))%real_kind/=e%real_kind)) then
                    call error(p,'Intrinsic arguments must have matching types'); return
                end if
            end if
        end do
        e%typ=t
        if(name=='abs'.and.t==ty_complex) e%typ=ty_real
        if(name=='selected_int_kind') then
            if(t/=ty_integer.or.e%rank/=0) call error(p,'SELECTED_INT_KIND requires scalar INTEGER')
            e%typ=ty_integer; e%real_kind=4
        end if
        if(name=='real'.or.name=='int'.or.name=='nint'.or.name=='floor'.or.name=='ceiling') then
            e%typ=ty_integer; e%real_kind=4
            if(name=='real') then
                e%typ=ty_real
                if(t==ty_complex) e%real_kind=p%prog%expressions(e%args(1))%real_kind
            end if
            if(n==2) then
                if(p%prog%expressions(e%args(2))%typ/=ty_integer.or.p%prog%expressions(e%args(2))%rank/=0) then
                    call error(p,display_name//' kind must be scalar INTEGER constant'); return
                end if
                call require_constant(p,e%args(2),display_name//' kind must be constant')
                call evaluate_constant(p%prog,e%args(2),kv,p%diag)
                if(p%diag%code/=0) return
                if(kv%i/=4.and.kv%i/=8) then
                    call error(p,display_name//' supports kinds 4 and 8'); return
                end if
                e%real_kind=int(kv%i)
            end if
        end if
        if(name=='dble') then
            e%typ=ty_real; e%real_kind=8
        end if
    end subroutine
end module
