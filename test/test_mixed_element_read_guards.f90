! SPDX-License-Identifier: MIT
program test_mixed_element_read_guards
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
        'integer :: u, i, ios, shares(2)' // nl // &
        'real :: prices(2)' // nl // &
        'character(6) :: words(2)' // nl // &
        'u = 20' // nl // &
        'i = 1' // nl // &
        "words = 'keep'" // nl // &
        "open(u,file='input',action='read',status='old')" // nl // &
        'read(u,*,iostat=ios) words(i),shares(i),prices(i)' // nl // &
        "if (ios /= 0 .or. words(1) /= 'red' .or. shares(1) /= 7 .or. prices(1) /= 2.5) error stop 1" // nl // &
        'close(u)' // nl // &
        'end program' // nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    type(io_registry_t) :: registry
    type(input_resource_t) :: input(1)
    integer :: ins, root, row, j, n

    n = 0; ins = 0
    input(1)%name = 'input'
    input(1)%data = 'red 7 2.5' // nl
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do j = 1,base%nc
        if(base%code(j)%op == op_read_external) ins = j
    end do
    call check(ins > 0,'READ marker present')
    root = base%code(ins)%items(1)
    row = base%expressions(root)%left
    call bind()
    call execute_program(base,diag,io_registry=registry)
    call check(diag%code == 0,'original mixed transfer executes')

    altered = base
    altered%code(ins)%items(2) = base%code(ins)%items(1)
    call denied('multiple elements from the same array')
    altered = base
    altered%expressions(root)%character_len = 5
    call denied('incorrect CHARACTER length metadata')
    altered = base
    altered%code(ins)%b = row
    call denied('IOSTAT aliases row selector')
    altered = base
    altered%symbols(base%expressions(root)%symbol)%is_target = .true.
    call denied('aliased TARGET backing')
    altered = base
    altered%expressions(root)%left = altered%ne + 1
    call denied('out-of-range row root')
    write(error_unit,'(a,i0)') 'PASS: mixed array-element READ metadata and source checks: ',n
contains
    subroutine bind()
        diag = diagnostic_t()
        call initialize_io_registry(registry,diag,resources=input)
        call check(diag%code == 0,'initialize allowed virtual input')
    end subroutine
    subroutine denied(label)
        character(*), intent(in) :: label
        call check(.not.valid_external_read(altered,altered%code(ins)), 'validator rejects ' // label)
        diag = diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code /= 0,'source attestation rejects ' // label)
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
