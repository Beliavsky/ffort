! SPDX-License-Identifier: MIT
program test_virtual_readwrite_runtime
    use iso_fortran_env, only: int64
    use fi_ir, only: diagnostic_t, program_t, op_open_write, valid_virtual_readwrite_replace
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, initialize_io_registry, get_output_resource, io_registry_t, &
        output_resource_t, input_resource_t, input_unit_t
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: opn='open(u,file="sink",action="readwrite",status="replace",iostat=io)'//nl
    character(*),parameter :: demand='if(io/=0)error stop 91'//nl
    character(*),parameter :: denied='if(io<=0)error stop 92'//nl
    type(output_resource_t) :: grants(1)
    type(input_resource_t) :: input(1)
    type(input_unit_t) :: legacy(1)
    type(io_registry_t) :: registry
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    character(:),allocatable :: bytes,saved
    logical :: exists
    integer :: pc,k,a,st
    grants(1)%name='sink'
    call reset_output()
    call run(opn//demand//'write(u,"(a)")"first"'//nl//'write(u,"(a)")"second"'//nl// &
        'rewind(u)'//nl//'read(u,"(a)") line'//nl//'if(line/="first")error stop 2'//nl)
    call demand_bytes('first'//nl//'second'//nl)
    call compile(opn,p)
    pc=0
    do k=1,p%nc
        if(p%code(k)%op==op_open_write)pc=k
    end do
    call require(pc>0,'locate virtual write OPEN')
    call require(valid_virtual_readwrite_replace(p,p%code(pc)),'exact READWRITE proof')
    a=p%code(pc)%items(1);st=p%code(pc)%items(2)
    do k=1,7
        bad=p
        select case(k)
        case(1);bad%code(pc)%items(3)=a
        case(2);bad%code(pc)%d=1
        case(3);bad%code(pc)%c=bad%code(pc)%a
        case(4);bad%expressions(st)%parenthesized=.true.
        case(5);bad%expressions(a)%lexical_block=1
        case(6);bad%code(pc)%end_target=pc+1
        case(7);bad%code(pc)%items(2)=a
        end select
        call require(.not.valid_virtual_readwrite_replace(bad,bad%code(pc)),'reject malformed readwrite OPEN')
        d=diagnostic_t()
        call execute_program(bad,d,io_registry=registry)
        call require(d%code==2,'raw malformed OPEN reports error')
        call demand_bytes('first'//nl//'second'//nl)
    end do
    ! Failed OPEN, including same-unit REPLACE with IOSTAT, may not reset cursor.
    call run(opn//denied//'read(u,"(a)") line'//nl//'if(line/="second")error stop 3'//nl)
    call demand_bytes('first'//nl//'second'//nl)
    call run('write(u,"(a)",advance="no") "never"'//nl,2)
    call demand_bytes('first'//nl//'second'//nl)
    call run('read(u,"(a)",iostat=io) line'//nl//'if(io>=0)error stop 4'//nl// &
        'write(u,"(a)",iostat=io) "never"'//nl//denied)
    call demand_bytes('first'//nl//'second'//nl)
    call run('rewind(u)'//nl//'write(u,"(a)") "replacement"'//nl//'close(u)'//nl)
    call demand_bytes('replacement'//nl)

    call reset_output()
    call run(opn//demand//'do k=1,20'//nl//'write(u,"(a)") repeat("a",50000)'//nl//'end do'//nl)
    call fetch()
    call require(exists.and.len(bytes)==1000020,'near byte limit writes are complete')
    saved=bytes
    call run('write(u,"(a)",iostat=io) repeat("b",50000)'//nl//denied)
    call demand_bytes(saved)
    call run('rewind(u)'//nl//'write(u,"(a)") "after-limit"'//nl//'close(u)'//nl)
    call demand_bytes('after-limit'//nl)

    input(1)%name='sink';input(1)%data='protected'//nl
    d=diagnostic_t();call initialize_io_registry(registry,d,resources=input)
    call require(d%code==0,'initialize input-only file')
    call run(opn//denied//'open(u,file="sink",action="read",status="old",iostat=io)'//nl//demand// &
        'read(u,"(a)") line'//nl//'if(line/="protected")error stop 5'//nl)
    legacy(1)%unit=24;legacy(1)%name='sink';legacy(1)%data='legacy'//nl
    d=diagnostic_t();call initialize_io_registry(registry,d,inputs=legacy)
    call require(d%code==0,'initialize legacy-only connection')
    call run(opn//denied//'read(u,"(a)") line'//nl//'if(line/="legacy")error stop 6'//nl)
    print '(a)','PASS: READWRITE byte/cursor rollback, authority, and seven forged instructions'
contains
    subroutine reset_output()
        d=diagnostic_t()
        call initialize_io_registry(registry,d,outputs=grants)
        call require(d%code==0,'reset explicit output authorization')
    end subroutine
    subroutine fetch()
        d=diagnostic_t()
        call get_output_resource(registry,'sink',bytes,exists,d)
        call require(d%code==0,'snapshot output bytes')
    end subroutine
    subroutine demand_bytes(expected)
        character(*),intent(in)::expected
        call fetch()
        call require(exists.and.len(bytes)==len(expected).and.bytes==expected,'preserve exact registry bytes')
    end subroutine
    subroutine compile(body,out)
        character(*),intent(in)::body
        type(program_t),intent(out)::out
        character(:),allocatable::source
        source='program p'//nl//'implicit none'//nl//'integer :: u,io,k'//nl//'character(20) :: line'//nl// &
            'u=24'//nl//body//'end program'//nl
        d=diagnostic_t();call parse_subset(source,out,d)
        call require(d%code==0,'parse native witness')
        call verify_frontend(source,out,d)
        call require(d%code==0,'independent source verification')
    end subroutine
    subroutine run(body,expected)
        character(*),intent(in)::body
        integer,intent(in),optional::expected
        type(program_t)::program
        integer::want
        want=0
        if(present(expected))want=expected
        call compile(body,program)
        call execute_program(program,d,max_steps=6000000_int64,io_registry=registry)
        call require(d%code==want,'execute native witness')
    end subroutine
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        if(allocated(d%message))print '(a)',d%message
        error stop label
    end subroutine
end program
