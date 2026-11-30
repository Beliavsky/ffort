! SPDX-License-Identifier: MIT
program test_e_scale_format_guards
    use iso_fortran_env, only: real64
    use ieee_arithmetic, only: ieee_value, ieee_quiet_nan
    use fi_ir, only: program_t, diagnostic_t, ty_real
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: output_resource_t, io_registry_t, initialize_io_registry, get_output_resource, execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='program p'//nl// &
        'integer :: u'//nl//'u=20'//nl// &
        'open(u,file="virtual",action="write",status="replace")'//nl// &
        'write(u,"(a)",advance="no") "prefix "'//nl// &
        'write(u,"(1P,E12.3)") 12.34567'//nl//'close(u)'//nl//'end program'
    type(output_resource_t) :: grant(1)
    type(io_registry_t) :: registry
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    character(:),allocatable :: bytes
    integer :: target,pc,e
    logical :: exists

    call parse_subset(src,p,d)
    call require(d%code==0,'parse source')
    call verify_frontend(src,p,d)
    call require(d%code==0,'verify source')
    target=0
    do pc=1,p%nc
        if(.not.allocated(p%code(pc)%format))cycle
        if(p%code(pc)%format=='(1P,E12.3)')target=pc
    end do
    call require(target>0,'find scaled instruction')
    e=p%code(target)%items(1)
    call require(p%expressions(e)%value%tag==ty_real,'native literal exists')
    grant(1)%name='virtual'
    call reset()
    call execute_program(p,d,io_registry=registry)
    call require(d%code==0,'run verified source')
    call expect('prefix    1.235E+01'//nl)

    bad=p
    bad%code(target)%format='(0P,E12.3)'
    call reject_adapter('even a legal but source-inconsistent scale must reject')

    bad=p
    bad%code(target)%format='(1P,F12.3)'
    call reject_adapter('mixed scaled format is not in source')
    call reject_runtime('plain E')

    bad=p
    bad%code(target)%format='(-128P,E12.3)'
    call reject_runtime('E precision')

    bad=p
    bad%code(target)%format='(1P,E12.3,1P,E12.3)'
    call reject_runtime('format descriptor')

    bad=p
    bad%expressions(e)%value%real_kind=16
    call reject_runtime('unsupported REAL kind')

    bad=p
    bad%expressions(e)%value%r=huge(1.0_real64)
    call reject_runtime('non-finite real result')

    bad=p
    bad%expressions(e)%value%r=ieee_value(1.0_real64,ieee_quiet_nan)
    call reject_runtime('non-finite real result')

    print '(a)','PASS: source, six native invalid plans/payloads, virtual output and retained pending bytes'
contains
    subroutine reset()
        d=diagnostic_t()
        call initialize_io_registry(registry,d,outputs=grant)
        call require(d%code==0,'initialize virtual output grant')
    end subroutine
    subroutine expect(want)
        character(*),intent(in) :: want
        d=diagnostic_t()
        call get_output_resource(registry,'virtual',bytes,exists,d)
        call require(d%code==0.and.exists,'read virtual byte snapshot')
        call require(len(bytes)==len(want).and.bytes==want,'virtual byte mismatch')
    end subroutine
    subroutine reject_adapter(label)
        character(*),intent(in) :: label
        d=diagnostic_t()
        call verify_frontend(src,bad,d)
        call require(d%code/=0,label)
    end subroutine
    subroutine reject_runtime(fragment)
        character(*),intent(in) :: fragment
        call reset()
        call execute_program(bad,d,io_registry=registry)
        call require(d%code==2,'bad raw IR must fail in runtime')
        call require(index(d%message,fragment)>0,'expected specific runtime guard '//fragment)
        call expect('prefix ')
    end subroutine
    subroutine require(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        if(allocated(d%message))print '(a)',d%message
        error stop label
    end subroutine
end program
