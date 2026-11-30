! SPDX-License-Identifier: MIT
module fi_driver
    use, intrinsic :: iso_fortran_env, only: int64, error_unit, output_unit
    use, intrinsic :: iso_c_binding, only: c_int, c_char, c_null_char
    use fi_ir
    use fi_version, only: interpreter_version, checkpoint_version, fortfront_revision
    use fi_repl, only: run_repl
    use fi_limits, only: max_source_bytes,max_tokens,max_combined_tokens
    use fi_fixed_form,only:normalize_fixed_source
    use fi_source_bundle,only:source_bundle_t,max_source_files,load_source_bundle,map_source_diagnostic
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, input_unit_t, validate_input_units, input_resource_t, io_registry_t, initialize_io_registry
    use fi_runtime, only: output_resource_t, get_output_resource
    use fi_runtime, only: environment_binding_t, validate_environment_bindings, standard_input_t, program_argument_t
    use fi_standard_input,only:read_standard_input_record,reset_standard_input_adapter
    implicit none
    private
    public :: compile_program, run_cli
    interface
        integer(c_int) function stdin_is_terminal() bind(C,name='fi_stdin_is_terminal')
            import c_int
        end function
        integer(c_int) function read_stdin_source(buffer,capacity,length) bind(C,name='fi_read_stdin_source')
            import c_int,c_char
            character(kind=c_char),intent(out)::buffer(*)
            integer(c_int),value::capacity
            integer(c_int),intent(out)::length
        end function
        integer(c_int) function load_input_bytes(path,buffer,capacity,length) bind(C,name='fi_load_input_file')
            import c_int,c_char
            character(kind=c_char),intent(in)::path(*)
            character(kind=c_char),intent(out)::buffer(*)
            integer(c_int),value::capacity
            integer(c_int),intent(out)::length
        end function
    end interface
contains
    subroutine compile_program(source,prog,diag,file_start_lines,allow_combined_source)
        character(*),intent(in)::source
        type(program_t),intent(out)::prog
        type(diagnostic_t),intent(out)::diag
        integer,intent(in),optional::file_start_lines(:)
        logical,intent(in),optional::allow_combined_source
        call parse_subset(source,prog,diag,file_start_lines,allow_combined_source)
        if(diag%code/=0) return
        call verify_frontend(source,prog,diag,structured_diagnostics=present(file_start_lines))
    end subroutine
    subroutine run_cli(status)
        integer,intent(out)::status
        character(:),allocatable::arg,filename,source,prompt,show_output,output_bytes,normalized
        type(source_bundle_t)::bundle
        character(4096)::source_paths(max_source_files)
        integer::source_count,source_lengths(max_source_files),source_form
        character(4096)::buf
        character(32)::limit_text
        character(4096)::input_paths(32)
        type(input_unit_t)::inputs(32)
        type(input_resource_t)::resources(32)
        type(output_resource_t)::outputs(32)
        type(environment_binding_t)::environment(64)
        integer::environment_count,program_arg_count
        type(program_argument_t)::program_args(64)
        type(io_registry_t)::registry
        type(standard_input_t)::standard_input
        character(4096)::resource_paths(32)
        integer::resource_count,resource_lengths(32),output_count
        integer::input_count,split,input_number,total_input,input_path_lengths(32)
        integer(c_int)::input_status,input_length
        character(kind=c_char),allocatable::input_buffer(:)
        type(program_t)::prog
        type(diagnostic_t)::diag,location
        integer::n,i,j,ios,length
        integer(int64)::steps
        logical::check,exists,force_repl,show_banner,terminal,batch_stdin,defer_check,large_component_records
        logical::warn_implicit_typing,wrap_int32
        status=0; check=.false.; steps=1000000_int64; filename='';input_count=0;resource_count=0
        output_count=0;show_output='';environment_count=0;source_count=0;source_form=0
        force_repl=.false.; show_banner=.true.; prompt='> '; batch_stdin=.false.; defer_check=.false.
        large_component_records=.false.;program_arg_count=0;warn_implicit_typing=.false.;wrap_int32=.false.
        call reset_standard_input_adapter()
        terminal=stdin_is_terminal()/=0
        n=command_argument_count(); i=1
        do while(i<=n)
            call get_command_argument(i,buf,length=length,status=ios)
            if(ios/=0) then
                call fail(diag,'Command argument is too long'); exit
            end if
            arg=buf(:length)
            select case(arg)
            case('--')
                if(source_count==0.or.force_repl)then
                    call fail(diag,'Program arguments after -- require named source files');exit
                end if
                if(n-i>size(program_args))then
                    call fail(diag,'At most 64 interpreted program arguments may be supplied');exit
                end if
                do j=i+1,n
                    call get_command_argument(j,buf,length=length,status=ios)
                    if(ios/=0.or.length<0.or.length>len(buf))then
                        call fail(diag,'Interpreted program argument exceeds 4096 characters');exit
                    end if
                    program_arg_count=program_arg_count+1
                    program_args(program_arg_count)%text=buf(:length)
                end do
                exit
            case('--help','-h')
                print '(a)', 'Usage: fortfront-interpreter [--check] [--max-steps N] [--input UNIT=PATH] [--resource NAME=PATH] [module.f90 ...] [main.f90]'
                print '(a)', '  --warn-implicit-typing  Suggest explicit data declarations for implicitly typed names (batch only).'
                print '(a)', '  --wrap-int32  Wrap runtime binary INTEGER(4) +, - and * (batch only; default is checked).'
                print '(a)', 'Source: 1 MiB per file or piped source; 2 MiB combined for multiple ordered files (includes separators).'
                print '(a,i0,a,i0,a)', 'Source token limits: ',max_tokens,' per file or piped source; ', &
                    max_combined_tokens,' combined for multiple ordered files.'
                print '(a)', 'After named source files, -- passes subsequent tokens to the interpreted program (up to 64). '
                print '(a)', 'A bounded scalar and rank-one/rank-two array Fortran prototype. See README.md for the exact subset.'
                print '(a)', 'Input: explicit read-only regular files, up to 32 units; 1 MiB each and 4 MiB total. --check never opens them.'
                print '(a)', '--binary-resource NAME=PATH binds one explicit read-only binary stream input.'
                print '(a)', 'Environment: --env NAME=VALUE supplies one exact binding (64 maximum; token <=4096 bytes). No host inheritance.'
                print '(a)', 'Virtual output: --output-resource NAME authorizes an absent in-memory file (no host writes).'
                print '(a)', '--show-output NAME emits the final text resource to stdout after a successful run; use once.'
                print '(a)', 'Named source execution READ(*) uses stdin; piped source and --check never read runtime stdin.'
                print '(a)', '--large-component-records: batch-only 288 KiB per record (default 64 KiB); --check remains parse-only.'
                print '(a)', 'No file: terminal starts a source-buffer REPL; piped stdin is batch source. --repl forces REPL.'
                print '(a)', 'REPL options: --interactive, --nologo, --prompt TEXT, --defer-check. .help describes the initial bounded subset.'
                print '(a)', 'Form: .f/.for/.ftn select bounded fixed form; --fixed-form or --free-form overrides all input files.'
                print '(a)', 'Exit status: 0 success, 1 source/options error, 2 runtime error.'
                return
            case('--version')
                print '(a)', 'fortfront-interpreter '//interpreter_version//'; checkpoint '//checkpoint_version// &
                    '; FortFront '//fortfront_revision
                return
            case('--repl','--interactive')
                force_repl=.true.
            case('--defer-check')
                defer_check=.true.
            case('--nologo')
                show_banner=.false.
            case('--prompt')
                i=i+1
                if(i>n) then
                    call fail(diag,'--prompt needs text'); exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length>128) then
                    call fail(diag,'--prompt text exceeds 128 characters'); exit
                end if
                prompt=buf(:length)
            case('--fixed-form','-ffixed-form')
                if(source_form==2)then
                    call fail(diag,'Conflicting --fixed-form and --free-form options');exit
                end if
                source_form=1
            case('--free-form','-ffree-form')
                if(source_form==1)then
                    call fail(diag,'Conflicting --fixed-form and --free-form options');exit
                end if
                source_form=2
            case('--check')
                check=.true.
            case('--warn-implicit-typing')
                warn_implicit_typing=.true.
            case('--large-component-records')
                if(large_component_records)then
                    call fail(diag,'--large-component-records may be supplied only once');exit
                end if
                large_component_records=.true.
            case('--env')
                i=i+1
                if(i>n.or.environment_count>=64)then
                    call fail(diag,'--env needs NAME=VALUE; at most 64 explicit bindings');exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length<2)then
                    call fail(diag,'--env needs NAME=VALUE of at most 4096 characters');exit
                end if
                split=index(buf(:length),'=')
                if(split<2)then
                    call fail(diag,'--env needs a nonempty NAME and equals sign');exit
                end if
                environment_count=environment_count+1
                environment(environment_count)%name=buf(:split-1)
                environment(environment_count)%value=buf(split+1:length)
            case('--output-resource')
                i=i+1
                if(i>n.or.input_count+resource_count+output_count>=32)then
                    call fail(diag,'--output-resource needs NAME; at most 32 total resources');exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length<1.or.length>len(buf))then
                    call fail(diag,'--output-resource needs a nonempty virtual NAME of at most 4096 characters');exit
                end if
                if(len_trim(buf(:length))==0.or.index(buf(:length),achar(0))/=0)then
                    call fail(diag,'--output-resource needs a nonempty virtual NAME');exit
                end if
                do j=1,output_count
                    if(trim(outputs(j)%name)==trim(buf(:length)))exit
                end do
                if(j<=output_count)then
                    call fail(diag,'duplicate --output-resource name');exit
                end if
                output_count=output_count+1;outputs(output_count)%name=buf(:length)
            case('--show-output')
                i=i+1
                if(i>n.or.len(show_output)>0)then
                    call fail(diag,'--show-output needs one NAME and may be used once');exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length<1.or.length>len(buf))then
                    call fail(diag,'--show-output needs a nonempty virtual NAME of at most 4096 characters');exit
                end if
                if(len_trim(buf(:length))==0.or.index(buf(:length),achar(0))/=0)then
                    call fail(diag,'--show-output needs a nonempty virtual NAME');exit
                end if
                show_output=buf(:length)
            case('--resource','--binary-resource')
                i=i+1
                if(i>n.or.resource_count+input_count+output_count>=32)then
                    call fail(diag,arg//' needs NAME=PATH; at most 32 total resources');exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length<3)then
                    call fail(diag,arg//' needs NAME=PATH');exit
                end if
                split=index(buf(:length),'=')
                if(split<2.or.split>=length)then
                    call fail(diag,arg//' needs nonempty NAME=PATH');exit
                end if
                resource_count=resource_count+1
                resources(resource_count)%name=buf(:split-1)
                resources(resource_count)%binary=arg=='--binary-resource'
                resource_paths(resource_count)=buf(split+1:length)
                resource_lengths(resource_count)=length-split
            case('--input')
                i=i+1
                if(i>n.or.input_count+resource_count+output_count>=32) then
                    call fail(diag,'--input needs UNIT=PATH; at most 32 units');exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0.or.length<3) then
                    call fail(diag,'--input needs a positive decimal UNIT=PATH');exit
                end if
                split=index(buf(:length),'=')
                if(split<2.or.split>=length) then
                    call fail(diag,'--input needs a positive decimal UNIT=PATH');exit
                end if
                do j=1,split-1
                    if(buf(j:j)<'0'.or.buf(j:j)>'9') exit
                end do
                if(j<split) then
                    call fail(diag,'--input unit must be a positive decimal INTEGER(4)');exit
                end if
                read(buf(:split-1),*,iostat=ios) input_number
                if(ios/=0) input_number=0
                if(input_number<=0.or.input_number==processor_output_unit) then
                    call fail(diag,'--input unit must be a positive decimal INTEGER(4)');exit
                end if
                do j=1,input_count
                    if(inputs(j)%unit==input_number) exit
                end do
                if(j<=input_count) then
                    call fail(diag,'duplicate --input unit');exit
                end if
                input_count=input_count+1
                inputs(input_count)%unit=input_number
                input_paths(input_count)=buf(split+1:length)
                input_path_lengths(input_count)=length-split
                inputs(input_count)%name=buf(split+1:length)
            case('--wrap-int32')
                wrap_int32=.true.
            case('--max-steps')
                i=i+1
                if(i>n) then
                    call fail(diag,'--max-steps needs a positive integer'); exit
                end if
                call get_command_argument(i,buf,length=length,status=ios)
                if(ios/=0 .or. length==0) then
                    call fail(diag,'Invalid --max-steps value'); exit
                end if
                do j=1,length
                    if(buf(j:j)<'0'.or.buf(j:j)>'9') exit
                end do
                if(j<=length) then
                    call fail(diag,'--max-steps needs a positive decimal integer'); exit
                end if
                read(buf(:length),*,iostat=ios) steps
                if(ios/=0) then
                    call fail(diag,'Invalid --max-steps value'); exit
                end if
                if(steps<=0) then
                    call fail(diag,'--max-steps must be positive'); exit
                end if
            case default
                if(len(arg)==0) then
                    call fail(diag,'Empty source filename'); exit
                end if
                if(arg(1:1)=='-') then
                    call fail(diag,'Unknown option: '//arg); exit
                end if
                if(source_count==max_source_files)then
                    call fail(diag,'At most 64 source files may be supplied');exit
                end if
                source_count=source_count+1
                source_paths(source_count)=arg;source_lengths(source_count)=len(arg)
                filename=arg
            end select
            i=i+1
        end do
        if(diag%code==0)call validate_environment_bindings(environment(:environment_count),diag)
        if(diag%code==0.and.len(show_output)>0)then
            do j=1,output_count
                if(trim(outputs(j)%name)==trim(show_output))exit
            end do
            if(j>output_count)call fail(diag,'--show-output requires matching --output-resource NAME')
        end if
        if(diag%code==0.and.(force_repl.or.(len(filename)==0.and.terminal))) then
            if(large_component_records)then
                call fail(diag,'--large-component-records is not accepted in REPL mode; use batch mode')
            else if(warn_implicit_typing)then
                call fail(diag,'--warn-implicit-typing is not accepted in REPL mode; use batch mode')
            else if(wrap_int32)then
                call fail(diag,'--wrap-int32 requires batch mode')
            else if(source_form/=0)then
                call fail(diag,'Source-form options are not accepted in REPL mode')
            else if(len(filename)>0.or.check.or.input_count+resource_count+output_count+environment_count>0) then
                call fail(diag,'REPL does not accept a source filename, --check, I/O resources, or --env; use batch mode')
            else
                call run_repl(status,steps,.true.,show_banner,prompt,defer_check)
                return
            end if
        end if
        if(diag%code==0.and.defer_check) call fail(diag,'--defer-check requires REPL mode')
        if(diag%code==0.and.len(filename)==0) then
            batch_stdin=.true.; filename='<stdin>'
            allocate(input_buffer(max_source_bytes),stat=ios)
            if(ios/=0) then
                call fail(diag,'Cannot allocate bounded stdin source buffer')
            else
                input_status=read_stdin_source(input_buffer,int(max_source_bytes,c_int),input_length)
                if(input_status==2) then
                    call fail(diag,'Stdin source exceeds 1048576-byte limit')
                else if(input_status/=0) then
                    call fail(diag,'Cannot read complete stdin source')
                else
                    allocate(character(int(input_length))::source,stat=ios)
                    if(ios/=0) then
                        call fail(diag,'Cannot allocate stdin source')
                    else
                        do j=1,int(input_length)
                            source(j:j)=input_buffer(j)
                        end do
                    end if
                end if
                deallocate(input_buffer)
            end if
        end if
        if(diag%code==0.and..not.batch_stdin)then
            call load_source_bundle(source_paths(:source_count),source_lengths(:source_count),bundle,source,filename,diag,source_form)
        end if
        if(diag%code==0.and.batch_stdin.and.source_form==1)then
            call normalize_fixed_source(source,normalized,diag)
            if(diag%code==0)call move_alloc(normalized,source)
        end if
        if(diag%code==0)then
            if(batch_stdin.and.source_form==1)then
                call compile_program(source,prog,diag,[1])
            else if(source_count>1.or.bundle%any_fixed)then
                call compile_program(source,prog,diag,bundle%starts(:bundle%count), &
                                     allow_combined_source=source_count>1)
            else
                call compile_program(source,prog,diag)
            end if
        end if
        if(diag%code==0.and.warn_implicit_typing)call warn_implicit_declarations(prog,bundle,filename,source)
        if(diag%code==0.and.source_count>1)then
            location=diagnostic_t();location%line=prog%end_line
            call map_source_diagnostic(bundle,location,filename)
        end if
        ! Parse and compile first. Checking source never opens input bindings.
        if(diag%code==0.and..not.check.and.input_count+resource_count+output_count>0) then
            allocate(input_buffer(1048576),stat=ios)
            if(ios/=0) call fail(diag,'Cannot allocate bounded input buffer')
            total_input=0
            do i=1,input_count
                if(diag%code/=0) exit
                input_status=load_input_bytes(input_paths(i)(:input_path_lengths(i))//c_null_char,input_buffer,1048576_c_int,input_length)
                select case(input_status)
                case(0)
                    total_input=total_input+int(input_length)
                    if(total_input>4194304) then
                        call fail(diag,'External input total byte limit exceeded (4194304)');exit
                    end if
                    allocate(character(int(input_length))::inputs(i)%data,stat=ios)
                    if(ios/=0) then
                        call fail(diag,'Cannot allocate bound input record');exit
                    end if
                    do j=1,int(input_length)
                        inputs(i)%data(j:j)=input_buffer(j)
                    end do
                case(1)
                    call fail(diag,'Cannot open explicit input file: '//trim(input_paths(i)))
                case(2)
                    call fail(diag,'Explicit input must be a regular file: '//trim(input_paths(i)))
                case(3)
                    call fail(diag,'Explicit input file exceeds 1048576-byte limit')
                case default
                    call fail(diag,'Cannot read complete stable input file: '//trim(input_paths(i)))
                end select
            end do
            do i=1,resource_count
                if(diag%code/=0) exit
                input_status=load_input_bytes(resource_paths(i)(:resource_lengths(i))//c_null_char,input_buffer,1048576_c_int,input_length)
                select case(input_status)
                case(0)
                    total_input=total_input+int(input_length)
                    if(total_input>4194304) then
                        call fail(diag,'External input total byte limit exceeded (4194304)');exit
                    end if
                    allocate(character(int(input_length))::resources(i)%data,stat=ios)
                    if(ios/=0) then
                        call fail(diag,'Cannot allocate bound input record');exit
                    end if
                    do j=1,int(input_length)
                        resources(i)%data(j:j)=input_buffer(j)
                    end do
                case(1)
                    call fail(diag,'Cannot open explicit input file: '//trim(resource_paths(i)))
                case(2)
                    call fail(diag,'Explicit input must be a regular file: '//trim(resource_paths(i)))
                case(3)
                    call fail(diag,'Explicit input file exceeds 1048576-byte limit')
                case default
                    call fail(diag,'Cannot read complete stable input file: '//trim(resource_paths(i)))
                end select
            end do
            if(allocated(input_buffer)) deallocate(input_buffer)
        end if
        if(diag%code==0.and..not.check)then
            call initialize_io_registry(registry,diag,resources(:resource_count),inputs(:input_count), &
                outputs=outputs(:output_count))
            if(diag%code==0)then
                if(batch_stdin)then
                    call execute_program(prog,diag,steps,program_name=filename, &
                        io_registry=registry,environment=environment(:environment_count), &
                        large_component_records=large_component_records,arguments=program_args(:program_arg_count),wrap_int32=wrap_int32)
                else
                    standard_input%reader=>read_standard_input_record
                    call execute_program(prog,diag,steps,program_name=filename, &
                        io_registry=registry,environment=environment(:environment_count),standard_input=standard_input, &
                        large_component_records=large_component_records,arguments=program_args(:program_arg_count),wrap_int32=wrap_int32)
                end if
            end if
        end if
        if(diag%code==0.and..not.check.and.len(show_output)>0)then
            call get_output_resource(registry,show_output,output_bytes,exists,diag)
            if(diag%code==0.and..not.exists)call fail(diag,'Requested virtual output was not created',code=2)
            if(diag%code==0)then
                write(output_unit,'(a)',advance='no',iostat=ios)output_bytes
                if(ios/=0)call fail(diag,'Cannot emit requested virtual output',code=2)
            end if
        end if
        ! The reusable runtime keeps its terse API diagnostic. Only the CLI
        ! knows which command-line budget was selected and how to change it.
        if(diag%code==2) then
            if(allocated(diag%message)) then
                if(diag%message=='execution step limit exceeded') then
                    write(limit_text,'(i0)') steps
                    diag%message=diag%message//' (current limit: '//trim(limit_text)// &
                        '); use --max-steps N to set the execution budget (positive 64-bit integer)'
                end if
            end if
        end if
        if(diag%code==3) then
            write(error_unit,'(a)') diag%message
            status=diag%stop_status;return
        end if
        if(diag%code/=0) then
            call map_source_diagnostic(bundle,diag,filename)
            if(len(filename)==0) filename='<command>'
            write(error_unit,'(a,":",i0,":",i0,": ",a)') filename,diag%line,diag%column,diag%message
            status=diag%code
        end if
    end subroutine
    subroutine warn_implicit_declarations(prog,bundle,filename,source)
        type(program_t),intent(in)::prog
        type(source_bundle_t),intent(in)::bundle
        character(*),intent(in)::filename,source
        type(diagnostic_t)::location
        character(:),allocatable::path,decl
        integer,allocatable::line_start(:)
        integer::s,i,n,ios
        ! Index physical source lines in the same combined, normalized text
        ! whose token coordinates were verified by the frontend.
        n=1
        do i=1,len(source)
            if(source(i:i)==achar(10))n=n+1
        end do
        allocate(line_start(n),stat=ios)
        if(ios==0)then
            n=1;line_start(n)=1
            do i=1,len(source)
                if(source(i:i)/=achar(10))cycle
                n=n+1;line_start(n)=i+1
            end do
        end if
        ! Emit only from the successfully source-verified symbol table, once
        ! for each symbol rather than once per use or procedure invocation.
        do s=1,prog%ns
            associate(v=>prog%symbols(s))
            if(.not.(v%is_implicit_main_scalar.or.v%is_implicit_main_do.or.v%is_implicit_main_output_do.or. &
                     v%is_implicit_procedure_scalar.or.v%intentless_implicit.or.v%intentless_lead_implicit.or. &
                     v%intentless_scalar_implicit.or.v%implicit_dimension_local))cycle
            decl=implicit_type_spelling(prog,v,source,line_start)
            if(len(decl)==0)cycle
            path=filename
            location=diagnostic_t()
            location%line=v%line
            location%column=v%column
            call map_source_diagnostic(bundle,location,path)
            write(error_unit,'(a,":",i0,":",i0,": warning: implicit typing for ",a,"; declare explicitly: ",a," :: ",a)') &
                path,location%line,location%column,trim(v%name),decl,trim(v%name)
            end associate
        end do
    end subroutine

    function implicit_type_spelling(prog,v,source,line_start) result(decl)
        type(program_t),intent(in)::prog
        type(symbol_t),intent(in)::v
        character(*),intent(in)::source
        integer,allocatable,intent(in)::line_start(:)
        character(:),allocatable::decl,selector
        character(24)::digits
        integer::f,e
        decl=''
        select case(v%typ)
        case(ty_integer)
            decl='integer'
            if(v%real_kind==4)return
        case(ty_real)
            decl='real'
            f=v%scope
            if(f>=1.and.f<=prog%np)then
                if(prog%procedures(f)%implicit_real_kind==v%real_kind)then
                    e=prog%procedures(f)%implicit_real_kind_expr
                    if(e>=1.and.e<=prog%ne)then
                        if(prog%expressions(e)%kind==ex_variable)then
                            ! The symbol's own name can be the remote spelling
                            ! of a USE rename. Use the actual verified token.
                            if(allocated(line_start))then
                                selector=implicit_selector_name(source,line_start, &
                                    prog%expressions(e)%line,prog%expressions(e)%column)
                                if(len(selector)>0)then
                                    decl=decl//'('//selector//')'
                                    return
                                end if
                            end if
                        end if
                    end if
                    ! Preserve a literal selector even for REAL(4).
                    write(digits,'(i0)')v%real_kind
                    decl=decl//'('//trim(digits)//')'
                    return
                end if
            end if
            if(v%real_kind==4)return
        case default
            return
        end select
        write(digits,'(i0)')v%real_kind
        decl=decl//'('//trim(digits)//')'
    end function
    function implicit_selector_name(source,line_start,line,column) result(name)
        character(*),intent(in)::source
        integer,intent(in)::line_start(:),line,column
        character(:),allocatable::name
        character(*),parameter::letters='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
        integer::first,last,limit,i,c
        name=''
        if(line<1.or.line>size(line_start).or.column<1)return
        first=line_start(line)+column-1
        limit=len(source)
        if(line<size(line_start))limit=line_start(line+1)-1
        if(first>limit)return
        if(index(letters,source(first:first))==0)return
        last=first
        do while(last<limit)
            if(index(letters//'0123456789_',source(last+1:last+1))==0)exit
            last=last+1
        end do
        if(last-first>=63)return
        name=source(first:last)
        do i=1,len(name)
            c=iachar(name(i:i))
            if(c>=iachar('A').and.c<=iachar('Z'))name(i:i)=achar(c+iachar('a')-iachar('A'))
        end do
    end function
end module
