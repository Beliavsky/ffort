! SPDX-License-Identifier: MIT
program test_open_file_element_guards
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
        'integer :: u, i, ios' // nl // &
        'character(8) :: names(2), mode' // nl // &
        'u = 20' // nl // &
        'i = 2' // nl // &
        "names(1) = 'other'" // nl // &
        "names(2) = 'sink'" // nl // &
        "mode = 'WrItE'" // nl // &
        "open(unit=u,file=names(i),iostat=ios,action=mode)" // nl // &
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
    integer :: opened, root, sub, j, n

    n = 0; opened = 0
    grants(1)%name = 'sink'
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do j = 1,base%nc
        if(base%code(j)%op == op_open_action) opened = j
    end do
    call check(opened > 0,'dynamic OPEN present')
    root = base%code(opened)%b
    sub = base%expressions(root)%left
    call check(base%expressions(root)%kind == ex_element .and. sub > 0,'FILE contains a scalar element')
    call bind()
    call execute_program(base,diag,io_registry=registry)
    call check(diag%code == 0,'original source executes')
    call snapshot()
    call check(exists,'original OPEN creates granted sink')

    altered = base
    altered%expressions(root)%left = root
    call denied('self-referential index')
    altered = base
    altered%expressions(root)%right = sub
    call denied('extra dimension index')
    altered = base
    altered%expressions(root)%character_len = 4
    call denied('wrong CHARACTER length')
    altered = base
    altered%symbols(base%expressions(root)%symbol)%is_optional = .true.
    call denied('unproved optional filename array')
    altered = base
    altered%expressions(sub)%column = altered%expressions(sub)%column + 1
    call check(valid_registry_inquire(altered,altered%code(opened)), 'index location not structural validity')
    call deny_frontend('inexact FILE subscript source occurrence')
    write(error_unit,'(a,i0)') 'PASS: OPEN FILE element metadata and source checks: ',n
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
