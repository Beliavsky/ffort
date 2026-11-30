! SPDX-License-Identifier: MIT
program test_open_position_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, io_registry_t, output_resource_t, &
                          initialize_io_registry, get_output_resource
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = 'program p'//nl//'implicit none'//nl// &
        'integer :: ios'//nl//'character(8) :: mode, other'//nl// &
        "mode='ReWiNd'"//nl//"other='append'"//nl// &
        "open(unit=20,file='sink',action='write',position=mode,iostat=ios)"//nl// &
        'if (ios /= 0) error stop 1'//nl//"write(20,'(a)') 'ok'"//nl//'close(20)'//nl//'end program'//nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(output_resource_t) :: grant(1)
    character(:), allocatable :: bytes
    logical :: exists, variable_position
    integer :: op, root, sym, other, j, n
    n=0; op=0; other=0
    grant(1)%name='sink'
    call parse_subset(source,base,diag)
    call check(diag%code==0,'parse')
    call verify_frontend(source,base,diag)
    call check(diag%code==0,'attest')
    do j=1,base%nc
        if(base%code(j)%op==op_open_write) op=j
    end do
    call check(op>0,'open')
    root=base%code(op)%items(3)
    sym=base%expressions(root)%symbol
    do j=1,base%ns
        if(base%symbols(j)%name=='other') other=j
    end do
    call check(other>0,'second variable')
    call check(valid_registry_inquire(base,base%code(op),variable_position),'valid IR')
    call check(variable_position,'dynamic classification')
    call bind()
    call execute_program(base,diag,io_registry=registry)
    call check(diag%code==0,'execute')
    call snapshot()
    call check(exists,'created resource')
    call check(bytes=='ok'//nl,'committed bytes')

    do j=1,12
        altered=base
        select case(j)
        case(1); altered%expressions(root)%parenthesized=.true.
        case(2); altered%expressions(root)%rank=1
        case(3); altered%symbols(sym)%is_optional=.true.
        case(4); altered%symbols(sym)%is_allocatable=.true.
        case(5); altered%symbols(sym)%is_dummy=.true.
        case(6); altered%symbols(sym)%is_target=.true.
        case(7); altered%expressions(root)%scope=-1
        case(8); altered%code(op)%items(1)=root
        case(9); altered%code(op)%items(2)=root
        case(10); altered%code(op)%items(3)=huge(0)
        case(11); altered%expressions(root)%character_len=65537
        case(12); altered%code(op)%items=[altered%code(op)%items,root,root]
        end select
        call denied()
    end do
    altered=base
    altered%expressions(root)%symbol=other
    call check(valid_registry_inquire(altered,altered%code(op)),'same type alternate symbol')
    call deny_source()
    altered=base
    altered%expressions(root)%column=altered%expressions(root)%column+1
    call check(valid_registry_inquire(altered,altered%code(op)),'structurally valid occurrence forgery')
    call deny_source()
    write(error_unit,'(a,i0)') 'PASS: writable OPEN POSITION assertions: ',n
contains
    subroutine bind()
        diag=diagnostic_t()
        call initialize_io_registry(registry,diag,outputs=grant)
        call check(diag%code==0,'initialize virtual grant')
    end subroutine
    subroutine snapshot()
        diag=diagnostic_t()
        call get_output_resource(registry,'sink',bytes,exists,diag)
        call check(diag%code==0,'snapshot')
    end subroutine
    subroutine deny_source()
        diag=diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code/=0,'adapter rejects forged operand')
    end subroutine
    subroutine denied()
        variable_position=.true.
        call check(.not.valid_registry_inquire(altered,altered%code(op),variable_position),'reject altered IR')
        call check(.not.variable_position,'failed IR does not return dynamic classification')
        call deny_source()
        call bind()
        call execute_program(altered,diag,io_registry=registry)
        call check(diag%code/=0,'runtime rejects altered IR')
        call snapshot()
        call check(.not.exists,'rejected OPEN creates nothing')
    end subroutine
    subroutine check(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        n=n+1
        if(ok)return
        write(error_unit,'(a)') 'FAIL: '//label
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
