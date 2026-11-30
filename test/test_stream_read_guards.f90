! SPDX-License-Identifier: MIT
program test_stream_read_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, io_registry_t, input_resource_t, initialize_io_registry
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'program p' // nl // &
        'implicit none' // nl // &
        'integer :: u, ios, a, b' // nl // &
        'u = 20' // nl // &
        "open(u,file='input',action='read',status='old',access='stream',form='unformatted')" // nl // &
        'read(unit=u,iostat=ios) a,b' // nl // &
        'if (ios /= 0 .or. a /= 17 .or. b /= 29) stop 3' // nl // &
        'close(u)' // nl // &
        'end program' // nl
    type(program_t) :: base, mutated
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(input_resource_t) :: input(1)
    integer :: first, opened, unit_root, status_root, payload, n, k

    n = 0; first = 0; opened = 0
    input(1)%name = 'input'
    input(1)%data = achar(17) // repeat(achar(0),3) // achar(29) // repeat(achar(0),3)
    input(1)%binary = .true.
    call parse_subset(source, base, diag)
    call check(diag%code == 0, 'valid source parses')
    call verify_frontend(source, base, diag)
    call check(diag%code == 0, 'valid source attests')
    call reset_registry()
    call execute_program(base, diag, io_registry=registry)
    call check(diag%code == 0, 'valid source executes')
    do k = 1, base%nc
        if (base%code(k)%op == op_read_stream) first = k
        if (base%code(k)%op == op_open_read) opened = k
    end do
    call check(first > 0 .and. opened > 0, 'locate exact stream markers')
    unit_root = base%code(first)%a
    status_root = base%code(first)%c
    payload = base%code(first)%items(1)

    mutated = base
    mutated%code(first)%format = '*'
    call deny_read('formatted metadata')

    mutated = base
    mutated%code(first)%c = unit_root
    call deny_read('status aliases connected unit')

    mutated = base
    mutated%code(first)%items(1) = status_root
    call deny_read('status aliases data')

    mutated = base
    mutated%code(first)%items(2) = payload
    call deny_read('repeated destination')

    mutated = base
    mutated%expressions(payload)%parenthesized = .true.
    call deny_read('parenthesized destination')

    mutated = base
    mutated%code(first)%items(2) = mutated%ne + 1
    call deny_read('out-of-range destination expression')

    mutated = base
    mutated%symbols(base%expressions(payload)%symbol)%is_target = .true.
    call deny_read('not independently owned')

    mutated = base
    mutated%code(first)%items(:) = base%code(first)%items(2:1:-1)
    call check(valid_stream_read(mutated,mutated%code(first)), 'swapped list is structurally valid')
    call deny_source('reversed from source list')

    mutated = base
    mutated%code(first)%c = 0
    call check(valid_stream_read(mutated,mutated%code(first)), 'omitted status is structurally valid')
    call deny_source('source IOSTAT omitted')

    mutated = base
    mutated%code(opened)%items(2) = 0
    call deny_open('stream OPEN missing OLD status')

    mutated = base
    mutated%code(opened)%items(3) = mutated%code(opened)%items(4)
    call deny_open('stream READ OPEN unexpectedly includes position')

    write(error_unit,'(a,i0)') 'PASS: stream READ metadata and source checks: ', n
contains
    subroutine deny_read(label)
        character(*), intent(in) :: label
        call check(.not.valid_stream_read(mutated,mutated%code(first)), 'classifier rejects ' // label)
        call deny_source(label)
        call reset_registry()
        call execute_program(mutated, diag, io_registry=registry)
        call check(diag%code /= 0, 'runtime rejects ' // label)
    end subroutine

    subroutine deny_open(label)
        character(*), intent(in) :: label
        call check(.not.valid_registry_inquire(mutated,mutated%code(opened)), 'OPEN classifier rejects ' // label)
        call deny_source(label)
        call reset_registry()
        call execute_program(mutated, diag, io_registry=registry)
        call check(diag%code /= 0, 'runtime rejects OPEN ' // label)
    end subroutine

    subroutine deny_source(label)
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call verify_frontend(source, mutated, diag)
        call check(diag%code /= 0, 'source attestation rejects ' // label)
    end subroutine

    subroutine reset_registry()
        diag = diagnostic_t()
        call initialize_io_registry(registry, diag, resources=input)
        call check(diag%code == 0, 'bind authorized binary input')
    end subroutine

    subroutine check(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        n = n + 1
        if (ok) return
        write(error_unit,'(a)') 'FAIL: ' // label
        if (allocated(diag%message)) write(error_unit,'(a)') diag%message
        error stop 1
    end subroutine
end program
