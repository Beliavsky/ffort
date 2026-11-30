! SPDX-License-Identifier: MIT
program test_stream_write_guards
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
        'integer :: u, ios, v(2)' // nl // &
        'u = 20' // nl // &
        'v = [3,4]' // nl // &
        "open(u,file='sink',action='write',status='replace',access='stream',form='unformatted')" // nl // &
        'write(u) 17' // nl // &
        'write(unit=u,iostat=ios) shape(v),v' // nl // &
        'close(u)' // nl // &
        'end program' // nl
    type(program_t) :: base, mutated
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(output_resource_t) :: grant(1)
    character(:), allocatable :: bytes, baseline
    logical :: exists
    integer :: op, first, second, unit_root, status_root, payload, access_mode, form_mode, n, k

    n = 0; op = 0; first = 0; second = 0
    grant(1)%name = 'sink'
    call parse_subset(source, base, diag)
    call check(diag%code == 0, 'valid source parses')
    call verify_frontend(source, base, diag)
    call check(diag%code == 0, 'valid source attests')
    call reset_registry()
    call execute_program(base, diag, io_registry=registry)
    call check(diag%code == 0, 'valid IR executes')
    call snapshot()
    call check(exists .and. len(bytes) == 16, 'valid transfer created binary fixture')
    baseline = bytes
    do k = 1, base%nc
        select case (base%code(k)%op)
        case (op_open_write)
            op = k
        case (op_write_stream)
            if (first == 0) then
                first = k
            else
                second = k
            end if
        end select
    end do
    call check(op > 0 .and. first > op .and. second > first, 'identified guard targets')
    call check(size(base%code(op)%items) == 5, 'found exact stream OPEN shape')
    unit_root = base%code(second)%a
    status_root = base%code(second)%c
    payload = base%code(second)%items(2)
    access_mode = base%code(op)%items(4)
    form_mode = base%code(op)%items(5)

    mutated = base
    mutated%code(second)%format = '*'
    call deny_write('formatted metadata on stream marker')

    mutated = base
    mutated%code(second)%a = status_root
    call deny_write('unit root does not denote cached unit symbol')

    mutated = base
    mutated%code(second)%c = unit_root
    call deny_write('IOSTAT aliases connected unit binding')

    mutated = base
    mutated%expressions(payload)%real_kind = 8
    call deny_write('unsupported integer payload kind')

    mutated = base
    mutated%expressions(payload)%rank = 3
    call deny_write('rank-three payload')

    mutated = base
    mutated%code(second)%items(2) = mutated%ne + 1
    call deny_write('out-of-range payload root')

    mutated = base
    mutated%expressions(unit_root)%parenthesized = .true.
    call deny_write('parenthesized unit designator')

    mutated = base
    mutated%code(second)%items = [base%code(second)%items(2), base%code(second)%items(1)]
    call check(valid_stream_write(mutated, mutated%code(second)), 'swapped payload list is structurally valid')
    call deny_source('payload roots reversed relative to producer statement')

    mutated = base
    mutated%code(second)%c = 0
    call check(valid_stream_write(mutated, mutated%code(second)), 'status-free stream marker structurally valid')
    call deny_source('omitted producer IOSTAT')

    mutated = base
    mutated%code(op)%items(4:5) = [form_mode, access_mode]
    call deny_open('swapped ACCESS and FORM roots')

    mutated = base
    mutated%code(op)%items(1) = 0
    call deny_open('stream OPEN without explicit ACTION')

    mutated = base
    mutated%expressions(access_mode)%parenthesized = .true.
    call deny_open('wrapped ACCESS root')

    ! A legal formatted OPEN is not proof of a stream OPEN in the source.
    mutated = base
    mutated%code(op)%items = base%code(op)%items(1:3)
    call check(valid_registry_inquire(mutated, mutated%code(op)), 'three-slot formatted marker structurally valid')
    call deny_source('forged removal of ACCESS and FORM from source OPEN')

    write(error_unit,'(a,i0)') 'PASS: stream OPEN/WRITE metadata guard checks: ', n
contains
    subroutine deny_write(label)
        character(*), intent(in) :: label
        call check(.not.valid_stream_write(mutated, mutated%code(second)), 'classifier rejects ' // label)
        call deny_source(label)
        call reset_registry()
        call execute_program(mutated, diag, io_registry=registry)
        call check(diag%code /= 0, 'runtime rejects ' // label)
        call snapshot()
        if (exists) then
            call check(bytes == baseline(1:4), 'no forged bytes appended for ' // label)
        else
            call check(len(bytes) == 0, 'no forged bytes created for ' // label)
        end if
    end subroutine

    subroutine deny_open(label)
        character(*), intent(in) :: label
        call check(.not.valid_registry_inquire(mutated, mutated%code(op)), 'classifier rejects ' // label)
        call deny_source(label)
        call reset_registry()
        call execute_program(mutated, diag, io_registry=registry)
        call check(diag%code /= 0, 'runtime rejects ' // label)
        call snapshot()
        call check(.not.exists .and. len(bytes) == 0, 'forged OPEN did not create any resource for ' // label)
    end subroutine

    subroutine deny_source(label)
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call verify_frontend(source, mutated, diag)
        call check(diag%code /= 0, 'adapter rejects ' // label)
    end subroutine

    subroutine reset_registry()
        diag = diagnostic_t()
        call initialize_io_registry(registry, diag, outputs=grant)
        call check(diag%code == 0, 'initialize authorized virtual sink')
    end subroutine

    subroutine snapshot()
        diag = diagnostic_t()
        call get_output_resource(registry, 'sink', bytes, exists, diag, allow_binary=.true.)
        call check(diag%code == 0, 'retrieve virtual sink metadata')
        call check(allocated(bytes), 'snapshot returns initialized byte string')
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
end program test_stream_write_guards
