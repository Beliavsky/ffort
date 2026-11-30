! SPDX-License-Identifier: MIT
program test_inquire_file_opened_guards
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
        'integer :: u, number' // nl // &
        'logical :: opened' // nl // &
        'character(8) :: file, mode' // nl // &
        'u = 20' // nl // &
        "file = 'source'" // nl // &
        "open(u,file=file,action='read',status='old')" // nl // &
        'inquire(action=mode,file=file,number=number,opened=opened)' // nl // &
        "if (.not. opened .or. number /= 20 .or. mode /= 'READ') error stop 1" // nl // &
        'close(u)' // nl // &
        'end program' // nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(input_resource_t) :: input(1)
    integer :: query, j, n

    n = 0; query = 0
    input(1)%name = 'source'
    input(1)%data = 'still here' // nl
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do j = 1,base%nc
        if(base%code(j)%op == op_inquire_file_opened_number_action) query = j
    end do
    call check(query > 0,'compound marker present')
    call bind()
    call execute_program(base,diag,io_registry=registry)
    call check(diag%code == 0,'original source executes')

    altered = base
    altered%code(query)%c = base%code(query)%a
    call denied('FILE and ACTION name same storage')
    altered = base
    altered%code(query)%b = base%code(query)%c
    call denied('wrong NUMBER type')
    altered = base
    altered%code(query)%items = [base%code(query)%a]
    call denied('unexpected control')
    altered = base
    altered%code(query)%c = altered%ne + 1
    call denied('out-of-range ACTION')
    altered = base
    altered%code(query)%d = 0
    call denied('missing OPENED')
    altered = base
    altered%code(query)%d = base%code(query)%b
    call denied('OPENED has NUMBER type and alias')
    altered = base
    altered%code(query)%d = altered%ne + 1
    call denied('out-of-range OPENED')
    altered = base
    altered%expressions(base%code(query)%c)%column = altered%expressions(base%code(query)%c)%column + 1
    call check(valid_inquire_file_opened_number_action(altered,altered%code(query)), 'location not structural validity')
    call deny_frontend('inexact ACTION source occurrence')
    write(error_unit,'(a,i0)') 'PASS: INQUIRE FILE/OPENED metadata and source checks: ',n
contains
    subroutine bind()
        diag = diagnostic_t()
        call initialize_io_registry(registry,diag,resources=input)
        call check(diag%code == 0,'initialize allowed virtual input')
    end subroutine
    subroutine deny_frontend(label)
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code /= 0,'source attestation rejects ' // label)
    end subroutine
    subroutine denied(label)
        character(*), intent(in) :: label
        call check(.not.valid_inquire_file_opened_number_action(altered,altered%code(query)), 'validator rejects ' // label)
        call deny_frontend(label)
        call bind()
        call execute_program(altered,diag,io_registry=registry)
        call check(diag%code /= 0,'runtime rejects ' // label)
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
