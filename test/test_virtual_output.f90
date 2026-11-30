! SPDX-License-Identifier: MIT
program test_virtual_output
    use, intrinsic::iso_fortran_env,only:int64
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:input_resource_t,output_resource_t,io_registry_t,initialize_io_registry, &
        get_output_resource,execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    type(input_resource_t)::inputs(1),large(4)
    type(output_resource_t)::outputs(2),collision(1)
    type(io_registry_t)::registry,full
    type(program_t)::p,bad
    type(diagnostic_t)::d
    character(:),allocatable::data,before
    logical::exists
    integer::checks=0,j,k=0,write_pc
    inputs(1)%name='input';inputs(1)%data='41'//nl
    outputs(1)%name='out';outputs(2)%name='second'
    d=diagnostic_t();call initialize_io_registry(registry,d,resources=inputs,outputs=outputs)
    call expect(d%code==0,'initialize explicit read/write capabilities')
    call snapshot('out');call expect(.not.exists.and.len(data)==0,'authorized slot initially absent')
    call run('logical::e'//nl//'inquire(file="out",exist=e)'//nl//'if(e)error stop 1')
    call run('integer::s'//nl//'open(20,file="out",action="write",status="old",position="append",iostat=s)'//nl// &
        'if(s/=510)error stop 2')
    call snapshot('out');call expect(.not.exists,'failed OLD does not create output')
    call run('integer::s'//nl//'open(20,file="out",action="write",status="replace",iostat=s)'//nl// &
        'if(s/=0)error stop 3'//nl//'write(vu,"(i0)",iostat=s)7'//nl// &
        'if(s/=0)error stop 4'//nl//'close(20)')
    call snapshot('out');call expect(exists.and.data=='7'//nl,'formatted WRITE record extraction')
    call run('integer::u'//nl//'u=20'//nl//'open(u,file="out",action="write",position="append")'//nl// &
        'write(u,*)8'//nl//'close(u)')
    call snapshot('out');call expect(data=='7'//nl//' 8'//nl,'no-IOSTAT virtual fallback appends')
    call run('integer::x,u'//nl//'u=20'//nl//'open(20,file="out",action="read",status="old")'//nl// &
        'read(u,*)x'//nl//'if(x/=7)error stop 5'//nl//'read(u,*)x'//nl// &
        'if(x/=8)error stop 6'//nl//'close(20)')
    call run('integer::s,x,u'//nl//'u=20'//nl//'open(20,file="input",action="read",status="old")'//nl// &
        'write(vu,"(i0)",iostat=s)99'//nl//'if(s/=509)error stop 7'//nl// &
        'read(u,*)x'//nl//'if(x/=41)error stop 8'//nl//'close(20)')
    call run('integer::s,x,u'//nl//'u=20'//nl//'x=123'//nl// &
        'open(20,file="out",action="write",status="old",position="append")'//nl// &
        'read(u,*,iostat=s)x'//nl//'if(s/=509.or.x/=123)error stop 9'//nl//'close(20)')
    call run('integer::u'//nl//'u=20'//nl// &
        'open(u,file="out",action="write",status="old",position="append")'//nl// &
        'write(u,"(i0)",iostat=u)u'//nl//'if(u/=0)error stop 10'//nl//'close(20)')
    call snapshot('out');call expect(data=='7'//nl//' 8'//nl//'20'//nl,'UNIT and IOSTAT alias captures old UNIT')
    before=data
    call compile('integer::x'//nl//'open(20,file="out",action="write",position="append")'//nl// &
        'write(vu,"(i0)")x')
    d=diagnostic_t();call execute_program(p,d,io_registry=registry)
    call expect(d%code/=0,'undefined WRITE item fails before record commit')
    call snapshot('out');call expect(data==before,'fatal render preserves bytes')
    call run('write(vu,"(i0)")9'//nl//'close(20)')
    call snapshot('out');call expect(data==before//'9'//nl,'busy guard released after fatal render')
    ! The invalid native opcode must not inherit op_print's absent-IOSTAT exception.
    call compile('integer::s'//nl//'write(vu,"(i0)",iostat=s)4')
    write_pc=0
    do j=1,p%nc
        if(p%code(j)%op==op_write_external)write_pc=j
    end do
    call expect(write_pc>0,'external WRITE opcode found')
    bad=p;bad%code(write_pc)%c=0
    d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
    call expect(d%code/=0,'forged absent IOSTAT in dedicated opcode rejected')
    do k=1,5
        bad=p
        select case(k)
        case(1);bad%code(write_pc)%c=-1
        case(2);bad%code(write_pc)%c=p%ne+1
        case(3);bad%code(write_pc)%a=p%ne+1
        case(4);bad%code(write_pc)%items(1)=p%ne+1
        case(5);bad%code(write_pc)%format_expr=p%ne+1
        end select
        d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
        call expect(d%code/=0,'malformed external WRITE operand bounds reject safely')
    end do

    do k=1,3
        bad=p
        select case(k)
        case(1)
            deallocate(bad%procedures)
            allocate(bad%procedures(0:size(p%procedures)-1))
            bad%procedures(:)=p%procedures
        case(2)
            deallocate(bad%expressions)
            allocate(bad%expressions(0:size(p%expressions)-1))
            bad%expressions(:)=p%expressions
        case(3)
            deallocate(bad%symbols)
            allocate(bad%symbols(0:size(p%symbols)-1))
            bad%symbols(:)=p%symbols
        end select
        call expect(.not.valid_external_write(bad,bad%code(write_pc)), &
            'public external WRITE validator rejects shifted storage bounds')
    end do
    ! Each complete statement fits, but the sixteenth appended record exceeds 1MiB.
    call run('integer::i,s'//nl//'character(len=65536)::text'//nl// &
        "text=repeat('x',65536)"//nl// &
        'open(20,file="out",action="write",status="replace")'//nl// &
        'do i=1,15'//nl//'write(vu,"(a)",iostat=s)text'//nl// &
        'if(s/=0)error stop 11'//nl//'end do'//nl// &
        'write(vu,"(a)",iostat=s)text'//nl//'if(s/=511)error stop 12'//nl//'close(20)')
    call snapshot('out');call expect(len(data)==15*65537,'recoverable file cap leaves previous records intact')
    before=data
    collision(1)%name='input'
    d=diagnostic_t();call initialize_io_registry(registry,d,resources=inputs,outputs=collision)
    call expect(d%code/=0,'output authority cannot collide with readonly resource')
    call snapshot('out');call expect(data==before,'failed initialization retains registry and outputs')
    do j=1,4
        block
            character(1)::number
            write(number,'(i1)')j
            large(j)%name='large'//number;large(j)%data=repeat('a',1048576)
        end block
    end do
    d=diagnostic_t();call initialize_io_registry(full,d,resources=large,outputs=outputs)
    call expect(d%code==0,'aggregate-cap input initialization')
    call compile('integer::s'//nl//'open(20,file="out",action="write",status="replace")'//nl// &
        'write(vu,"(i0)",iostat=s)1'//nl//'if(s/=511)error stop 13'//nl//'close(20)')
    d=diagnostic_t();call execute_program(p,d,io_registry=full)
    call expect(d%code==0,'aggregate cap includes readonly inputs')
    d=diagnostic_t();call get_output_resource(full,'out',data,exists,d)
    call expect(d%code==0.and.exists.and.len(data)==0,'failed aggregate WRITE leaves empty created file')
    call run('open(20,file="second",action="write",position="append")'//nl// &
        'write(vu,"(a)")"ok"'//nl//'close(20)')
    call snapshot('second');call expect(exists.and.data=='ok'//nl,'UNKNOWN APPEND creates absent authorized output')
    call run('call emit()'//nl//'contains'//nl//'subroutine emit()'//nl// &
        'integer::u'//nl//'u=20'//nl// &
        'open(u,file="second",action="write",position="append")'//nl// &
        'write(u,"(a)")"procedure"'//nl//'close(u)'//nl//'end subroutine')
    call snapshot('second');call expect(data=='ok'//nl//'procedure'//nl,'procedure virtual WRITE without IOSTAT')
    call run('open(20,file="second",action="write",position="append")'//nl// &
        'write(vu,*)'//nl//"write(vu,*)'x  '"//nl//'close(20)')
    call snapshot('second')
    call expect(data=='ok'//nl//'procedure'//nl//nl//' x  '//nl, &
        'list buffer compaction preserves trailing blanks and empty newline, no capacity suffix')
    ! Independent malicious IR cannot use a nominally PURE item call to close
    ! a connection while the outer output record is staged.
    call snapshot('second');before=data
    call compile('integer::s'//nl// &
        'open(20,file="second",action="write",position="append")'//nl// &
        'write(vu,"(i0)",iostat=s)f()'//nl//'contains'//nl// &
        'pure integer function f()'//nl//'f=1'//nl//'end function')
    bad=p
    do j=1,bad%nc
        if(bad%code(j)%scope/=1)cycle
        if(bad%code(j)%op/=op_assign)cycle
        bad%code(j)=instruction_t(op=op_close_keep,scope=1)
        exit
    end do
    d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
    call expect(d%code/=0,'shared busy guard rejects nested registry mutation')
    if(allocated(d%message))call expect(index(d%message,'recursive virtual-file')>0,'busy guard diagnostic')
    call snapshot('second');call expect(data==before,'nested mutation cannot change staged output')
    call run('close(20)'//nl//'open(20,file="second",action="write",position="append")'//nl// &
        'write(vu,"(a)")"retry"'//nl//'close(20)')
    call snapshot('second');call expect(data==before//'retry'//nl,'busy guard releases on nested error')
    print *,'Virtual output native checks:',checks
contains
    subroutine compile(body)
        character(*),intent(in)::body
        character(:),allocatable::source,line
        integer::at,ending
        at=1
        do while(at<=len(body))
            ending=index(body(at:),nl)
            if(ending==0)then
                ending=len(body)+1
            else
                ending=at+ending-1
            end if
            line=body(at:ending-1)
            if(index(line,'integer')/=1.and.index(line,'character')/=1.and. &
               index(line,'logical')/=1.and.index(line,'real')/=1)exit
            at=ending+1
        end do
        source='program p'//nl//'implicit none'//nl//'integer::vu'//nl// &
            body(:at-1)//'vu=20'//nl//body(at:)//nl//'end program'
        d=diagnostic_t();call parse_subset(source,p,d)
        call expect(d%code==0,'parse virtual output fixture')
        d=diagnostic_t();call verify_frontend(source,p,d)
        call expect(d%code==0,'verify virtual output fixture')
    end subroutine
    subroutine run(body)
        character(*),intent(in)::body
        call compile(body)
        d=diagnostic_t();call execute_program(p,d,io_registry=registry)
        call expect(d%code==0,'execute virtual output fixture')
    end subroutine
    subroutine snapshot(name)
        character(*),intent(in)::name
        d=diagnostic_t();call get_output_resource(registry,name,data,exists,d)
        call expect(d%code==0,'extract authorized output snapshot')
    end subroutine
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,'case',k
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
