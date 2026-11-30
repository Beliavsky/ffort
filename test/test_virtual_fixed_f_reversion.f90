! SPDX-License-Identifier: MIT
program test_virtual_fixed_f_reversion
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, initialize_io_registry, get_output_resource, &
        io_registry_t, output_resource_t, fixed_external_format_unit
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl//'integer, parameter :: iu=20'//nl// &
        'real(8) :: x(10000)'//nl//'x=1.25_8'//nl//'write(iu,"(f10.6)") x'//nl//'end program'
    type(program_t)::p,bad,opener
    type(diagnostic_t)::d
    type(output_resource_t)::outputs(1)
    type(io_registry_t)::registry
    integer :: trial,k,pc,a,s
    character(:),allocatable::data,saved
    logical::exists
    trial=0
    outputs(1)%name='sink'
    call initialize_io_registry(registry,d,outputs=outputs)
    call expect(d%code==0,'initialize virtual registry')
    call parse_subset('open(20,file="sink",status="replace",action="write")'//nl//'end program',opener,d)
    call expect(d%code==0,'parse virtual open')
    call execute_program(opener,d,max_steps=100000_int64,io_registry=registry)
    call expect(d%code==0,'open registered virtual connection')
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse bounded array WRITE')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'verify exact array WRITE')
    call execute_program(p,d,max_steps=500000_int64,io_registry=registry)
    call expect(d%code==0,'advance one record per value')
    call fetch()
    call expect(exists.and.data==repeat('  1.250000'//nl,10000),'preserve all bytes across chunk boundary')
    saved=data
    pc=0
    do k=1,p%nc
        if(p%code(k)%op==op_print.and.p%code(k)%a>0)pc=k
    end do
    call expect(pc>0,'locate unit-backed output instruction')
    a=p%code(pc)%a;s=p%expressions(a)%symbol
    call expect(fixed_external_format_unit(p,p%code(pc)),'known virtual unit proof')
    do trial=1,7
        bad=p
        select case(trial)
        case(1); bad%code(pc)%advance_mode=1
        case(2); bad%code(pc)%format='(f10.6,1x)'
        case(3); bad%symbols(s)%parameter_ready=.false.
        case(4); bad%code(pc)%a=p%ne+1
        case(5); bad%code(pc)%a=0
        case(6); bad%expressions(a)%rank=1
        case(7)
            bad%symbols(s)%constant_value%i=int(processor_output_unit,int64)
        end select
        if(trial/=2)call expect(.not.fixed_external_format_unit(bad,bad%code(pc)), &
            'ineligible unit metadata is not a large virtual transfer')
        d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64,io_registry=registry)
        call expect(d%code==2,'malformed or out-of-scope WRITE rejected')
        call fetch()
        call expect(exists.and.data==saved,'failed WRITE preserves committed bytes')
    end do
    print '(a)','PASS: long virtual fixed F with 7 rollback guards'
contains
    subroutine fetch()
        d=diagnostic_t()
        call get_output_resource(registry,'sink',data,exists,d)
        call expect(d%code==0,'retrieve output resource')
    end subroutine
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
