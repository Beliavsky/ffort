! SPDX-License-Identifier: MIT
program test_open_action_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, io_registry_t, output_resource_t, &
                          initialize_io_registry, get_output_resource
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'program p' // nl // &
        'implicit none' // nl // &
        'integer :: u, ios' // nl // &
        'character(8) :: mode' // nl // &
        'u = 20' // nl // &
        "mode = 'WrItE'" // nl // &
        "open(unit=u,file='sink',iostat=ios,action=mode)" // nl // &
        'if (ios /= 0) error stop 3' // nl // &
        'write(u,*) 37' // nl // &
        'close(u)' // nl // &
        'end program' // nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(output_resource_t) :: grants(1)
    character(:), allocatable :: bytes
    logical :: exists
    integer :: opened, root, j, n

    n = 0; opened = 0
    grants(1)%name = 'sink'
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do j = 1,base%nc
        if(base%code(j)%op == op_open_action) opened = j
    end do
    call check(opened > 0,'dynamic marker present')
    root = base%code(opened)%items(1)
    call bind()
    call execute_program(base,diag,io_registry=registry)
    call check(diag%code == 0,'original source executes')
    call snapshot()
    call check(exists,'original OPEN creates granted sink')

    altered = base
    altered%code(opened)%items(1) = altered%code(opened)%b
    call denied('FILE literal used as a dynamic selector')
    altered = base
    altered%code(opened)%items = [root,root]
    call denied('unexpected additional control')
    altered = base
    altered%code(opened)%d = 1
    call denied('NEWUNIT flag')
    altered = base
    altered%expressions(root)%parenthesized = .true.
    call denied('parenthesized selector')
    altered = base
    altered%symbols(base%expressions(root)%symbol)%is_optional = .true.
    call denied('nonrequired selector')
    altered = base
    altered%code(opened)%c = 0
    call check(valid_registry_inquire(altered,altered%code(opened)), 'omitted IOSTAT shape valid')
    call deny_frontend('missing source IOSTAT')
    altered = base
    altered%expressions(root)%column = altered%expressions(root)%column + 1
    call check(valid_registry_inquire(altered,altered%code(opened)), 'selector location not structural validity')
    call deny_frontend('inexact ACTION source occurrence')
    write(error_unit,'(a,i0)') 'PASS: dynamic OPEN metadata and source checks: ',n
contains
    subroutine bind()
        diag = diagnostic_t()
        call initialize_io_registry(registry,diag,outputs=grants)
        call check(diag%code == 0,'initialize virtual grant')
    end subroutine
    subroutine snapshot()
        diag = diagnostic_t()
        call get_output_resource(registry,'sink',bytes,exists,diag)
        call check(diag%code == 0,'resource snapshot succeeds')
    end subroutine
    subroutine deny_frontend(label)
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code /= 0,'source attestation rejects ' // label)
    end subroutine
    subroutine denied(label)
        character(*), intent(in) :: label
        call check(.not.valid_registry_inquire(altered,altered%code(opened)), 'validator rejects ' // label)
        call deny_frontend(label)
        call bind()
        call execute_program(altered,diag,io_registry=registry)
        call check(diag%code /= 0,'runtime rejects ' // label)
        call snapshot()
        call check(.not.exists,'invalid OPEN does not create resource for ' // label)
    end subroutine
    subroutine check(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        n = n + 1
        if (ok) return
        write(error_unit,'(a)') 'FAIL: ' // label
        if (allocated(diag%message)) write(error_unit,'(a)') diag%message
        error stop 1
    end subroutine
end program
