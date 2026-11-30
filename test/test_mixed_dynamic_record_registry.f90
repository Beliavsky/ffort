! SPDX-License-Identifier: MIT
program test_mixed_record_stdout_registry
    use fi_ir, only: program_t, diagnostic_t
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, io_registry_t, output_resource_t, &
                          initialize_io_registry, get_output_resource
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: main = 'program p'//nl//'implicit none'//nl//'integer :: iu'//nl//'iu=20'//nl
    character(*), parameter :: finish = 'end program'//nl
    character(*), parameter :: format_open = "open(iu,file='sink',status='replace',action='write')"//nl
    character(*), parameter :: emitter = &
        'module sample'//nl// &
        'implicit none'//nl// &
        'type :: reg_stats'//nl// &
        'real(8) :: r2,rmse,aicc'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine emit()'//nl// &
        'integer :: iu,ideg,i1'//nl// &
        'character(100) :: fmt'//nl// &
        'type(reg_stats) :: xreg'//nl// &
        'real(8),allocatable :: coeff(:),std_err(:)'//nl// &
        'iu=20'//nl// &
        'ideg=2'//nl// &
        'i1=1'//nl// &
        ! UNIT policy must be checked before even evaluating this bad format
        ! or any of the undefined data values in the late operands.
        "fmt='deliberately invalid'"//nl// &
        'allocate(coeff(0:2),std_err(0:2))'//nl// &
        'write(iu,fmt) ideg,xreg,coeff(i1:),std_err(i1:)'//nl// &
        'end subroutine'//nl// &
        'end module'//nl
    type(io_registry_t) :: registry
    type(output_resource_t) :: outputs(2)
    type(diagnostic_t) :: diag
    character(:), allocatable :: bytes
    logical :: exists

    outputs(1)%name='sink'
    outputs(2)%name='unused'
    call initialize_io_registry(registry,diag,outputs=outputs)
    call require(diag%code==0,'registered explicit output grants')
    call run(main//format_open//"write(iu,'(a)') 'sentinel'"//nl//finish,0)
    call expect_sink('sentinel'//nl)
    call run(emitter//'program p'//nl//'use sample, only: emit'//nl//'implicit none'//nl// &
             'call emit()'//nl//finish,2)
    call require(allocated(diag%message),'nonstdout diagnostic exists')
    call require(index(diag%message,'requires the standard output unit')>0, &
                 'nonstdout policy runs before format and item evaluation')
    call expect_sink('sentinel'//nl)
    call get_output_resource(registry,'unused',bytes,exists,diag)
    call require(diag%code==0.and..not.exists,'unused grant remains absent')
    call run(main//"write(iu,'(a)') 'followup'"//nl//'close(iu)'//nl//finish,0)
    call expect_sink('sentinel'//nl//'followup'//nl)
    print '(a)', 'PASS: mixed formatted record cannot write to an authorized virtual unit'
contains
    subroutine run(src,expected)
        character(*),intent(in) :: src
        integer,intent(in) :: expected
        type(program_t) :: prog
        diag=diagnostic_t()
        call parse_subset(src,prog,diag)
        call require(diag%code==0,'source parses')
        call verify_frontend(src,prog,diag)
        call require(diag%code==0,'source independently verifies')
        call execute_program(prog,diag,io_registry=registry)
        call require(diag%code==expected,'execution result')
    end subroutine
    subroutine expect_sink(expected)
        character(*),intent(in) :: expected
        diag=diagnostic_t()
        call get_output_resource(registry,'sink',bytes,exists,diag)
        call require(diag%code==0.and.exists,'inspect registered sink')
        call require(bytes==expected,'registered bytes match')
    end subroutine
    subroutine require(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print '(a)', label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
