! SPDX-License-Identifier: MIT
program test_renamed_public_parameter_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = 'module origin'//nl// &
        'private'//nl//'integer, parameter, public :: original=8, same=8'//nl//'end module'//nl// &
        'module facade'//nl//'use origin, only: wp => original'//nl// &
        'private'//nl//'public :: wp'//nl//'end module'//nl// &
        'program demo'//nl//'use facade, only: wp'//nl//'implicit none'//nl// &
        'real(wp) :: x'//nl//'x=2.5_wp'//nl//'if (kind(x)/=8.or.x/=2.5_8) error stop 1'//nl//'end program'
    type(program_t) :: base,bad
    type(diagnostic_t) :: d
    integer :: j,trial,origin,same

    trial=0;origin=0;same=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'verify')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'execute')
    do j=1,base%ns
        if(base%symbols(j)%scope/=-1)cycle
        select case(base%symbols(j)%name)
        case('original');origin=j
        case('same');same=j
        end select
    end do
    call expect(min(origin,same)>0,'origin and equal-valued homonym')
    call expect(public_parameter_export(base,2,'wp')==origin,'alias identifies source declaration')
    call expect(public_parameter_export(base,2,'original')==0,'original spelling is not exported from facade')
    call expect(module_symbol_visible(base,origin,0).and..not.module_symbol_visible(base,same,0),'alias visibility')
    do trial=1,10
        bad=base
        select case(trial)
        case(1); bad%public_parameter_names(1,2)='original'
        case(2); bad%public_parameter_names(1,2)=''
        case(3); bad%public_parameter_names(2,2)='wp'
        case(4); bad%public_parameter_names(1,3)='wp'
        case(5); deallocate(bad%public_parameter_names)
        case(6)
            deallocate(bad%public_parameter_names)
            allocate(bad%public_parameter_names(1,1),source=repeat(' ',63))
        case(7); bad%public_parameter_symbols(1,2)=same
        case(8); bad%only_rename_symbols(1,1)=same
        case(9); bad%only_rename_symbols(1,1)=0
        case(10)
            bad%only_rename_symbols(1,1)=same
            bad%public_parameter_symbols(1,2)=same
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source proof rejects corrupted binding')
        if(trial==10)cycle ! Mutating both IDs to another legal mapping requires source attestation.
        call expect(.not.valid_public_parameter_exports(bad),'shared proof rejects corrupted metadata')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects corrupted metadata before execution')
    end do
    print '(a)', 'PASS: renamed parameter identity, 10 adapter and 9 runtime mutations'

contains

    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine expect
end program test_renamed_public_parameter_guards
