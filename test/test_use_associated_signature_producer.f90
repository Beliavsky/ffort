! SPDX-License-Identifier: MIT
program test_use_associated_signature_producer
    use fortfront_compiler, only: compiler_frontend_result_t,compiler_frontend_options_t, &
        compile_frontend_from_string,INPUT_MODE_STANDARD,OPERATING_MODE_STRICT
    use semantic_call_signature_checker, only: validate_call_signatures_in_arena
    use error_handling, only: error_collection_t,create_error_collection
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::modules= &
        'module shadow_mod'//nl//'implicit none'//nl//'private'//nl// &
        'public::tag,emit'//nl//'integer,parameter::tag=17'//nl//'contains'//nl// &
        'subroutine emit(x,title)'//nl//'real,intent(in)::x(:)'//nl// &
        'character(*),optional,intent(in)::title'//nl//'end subroutine'//nl//'end module'//nl// &
        'module generic_mod'//nl//'implicit none'//nl//'private'//nl//'public::emit'//nl// &
        'interface emit'//nl//'module procedure emit_real,emit_char'//nl//'end interface'//nl//'contains'//nl// &
        'subroutine emit_real(x,fmt_header)'//nl//'real,intent(in)::x(:)'//nl// &
        'character(*),intent(in),optional::fmt_header'//nl//'end subroutine'//nl// &
        'subroutine emit_char(x,fmt_header)'//nl//'character(*),intent(in)::x(:)'//nl// &
        'character(*),intent(in),optional::fmt_header'//nl//'end subroutine'//nl//'end module'//nl
    type(compiler_frontend_options_t)::options
    character(*),parameter::use_generic='use generic_mod,only:emit'//nl
    character(*),parameter::call_generic="call emit(x,fmt_header='header')"//nl
    character(*),parameter::only_alias='use shadow_mod,only:other=>emit'//nl
    character(*),parameter::open_alias='use shadow_mod,other=>emit'//nl

    options%input_mode=INPUT_MODE_STANDARD
    options%operating_mode=OPERATING_MODE_STRICT
    options%standardize=.false.
    options%run_semantics=.true.

    call check('unlisted direct specific','use shadow_mod,only:tag'//nl//use_generic,call_generic,.true.)
    call check('only rename hides remote spelling',only_alias//use_generic,call_generic,.true.)
    call check('ordinary rename hides remote spelling',open_alias//use_generic,call_generic,.true.)
    call check('plain only alias resolves remote specific',only_alias,"call other(x,title='header')"//nl,.true.,sweep_only=.true.)
    call check('aliased specific still rejects unknown keyword',only_alias,call_bad(),.false.,'Unknown keyword',sweep_only=.true.)
    call check('aliased specific still rejects duplicate keyword',only_alias, &
        "call other(x,title='a',title='b')"//nl,.false.,'Duplicate',sweep_only=.true.)
    print '(a)','USE-associated signature producer: six scoped cases passed'
contains
    function call_bad() result(text)
        character(:),allocatable::text
        text="call other(x,fmt_header='header')"//nl
    end function
    subroutine check(label,imports,call_source,expected,fragment,sweep_only)
        character(*),intent(in)::label,imports,call_source
        logical,intent(in)::expected
        character(*),optional,intent(in)::fragment
        logical,optional,intent(in)::sweep_only
        character(:),allocatable::source,diagnostics
        type(compiler_frontend_result_t)::front
        type(compiler_frontend_options_t)::current
        type(error_collection_t)::errors
        logical::pass
        integer::err
        source=modules//'program demo'//nl//imports//'implicit none'//nl// &
            'real::x(1)'//nl//'x=1'//nl//call_source//'end program'//nl
        current=options
        if(present(sweep_only))current%run_semantics=.not.sweep_only
        call compile_frontend_from_string(source,front,current)
        pass=front%success()
        diagnostics=''
        if(allocated(front%error_msg)) diagnostics=front%error_msg
        if(.not.current%run_semantics)then
            ! The interpreter deliberately rejects procedure USE renames, and
            ! the raw explicit-interface cache has its own restrictions.
            ! Exercise just the changed signature checker for these aliases.
            if(.not.pass)error stop 'could not parse raw alias fixture'
            errors=create_error_collection()
            call validate_call_signatures_in_arena(front%arena,errors,.true.)
            pass=.not.errors%has_errors()
            do err=1,errors%count
                diagnostics=diagnostics//errors%errors(err)%get_message()//nl
            end do
        end if
        if(pass.neqv.expected) then
            print '(a)',label
            print '(a)',diagnostics
            error stop 1
        end if
        if(present(fragment))then
            if(index(diagnostics,fragment)==0)then
                print '(a)',label
                print '(a)',diagnostics
                error stop 2
            end if
        end if
    end subroutine
end program
