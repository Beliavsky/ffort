! SPDX-License-Identifier: MIT
program test_use_parameter_rename_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module kind_mod'//nl//'implicit none'//nl// &
        'integer, parameter :: dp=8, sp=4, other=8'//nl//'end module'//nl// &
        'program p'//nl//'use kind_mod, only: wp => dp'//nl//'implicit none'//nl// &
        'real(wp) :: x'//nl//'x=1.5_wp'//nl// &
        'if (kind(x)/=8 .or. x/=1.5_8) error stop 1'//nl//'end program'
    type(program_t)::base,bad
    type(diagnostic_t)::d
    integer::j,trial,remote,alternative
    trial=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'source adapter')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'runtime kind and literal')
    remote=0;alternative=0
    do j=1,base%ns
        if(base%symbols(j)%name=='dp'.and.base%symbols(j)%scope==-1)remote=j
        if(base%symbols(j)%name=='other'.and.base%symbols(j)%scope==-1)alternative=j
    end do
    call expect(remote>0.and.alternative>0,'target and equal-valued unrelated parameter retained')
    call expect(base%nu==1.and.base%n_only(1)==1,'one USE ONLY item')
    call expect(base%only_names(1,1)=='wp','local USE ONLY spelling')
    call expect(allocated(base%only_rename_symbols),'parallel rename table')
    call expect(base%only_rename_symbols(1,1)==remote,'rename target points at canonical defining symbol')
    do trial=1,11
        bad=base
        select case(trial)
        case(1); bad%only_names(1,1)='wrong'
        case(2); bad%only_rename_symbols(1,1)=alternative
        case(3); bad%only_rename_symbols(1,1)=0
        case(4); bad%only_rename_symbols(1,1)=-1
        case(5); bad%only_rename_symbols(1,1)=base%ns+1
        case(6); bad%symbols(remote)%is_public=.false.
        case(7); bad%symbols(remote)%is_parameter=.false.
        case(8); bad%symbols(remote)%typ=ty_logical
        case(9); bad%symbols(remote)%scope=0
        case(10)
            deallocate(bad%only_rename_symbols)
            allocate(bad%only_rename_symbols(0,0))
        case(11); bad%use_only(1)=.false.
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects rename mutation')
        ! Valid-looking local spelling and equal-valued canonical parameter
        ! substitutions require independent source, unavailable at runtime.
        if(trial<=3)cycle
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed rename metadata')
        call expect(allocated(d%message),'runtime retains rename diagnostic')
        call expect(index(d%message,'rename')>0,'runtime reports rename metadata before executing')
    end do
    print '(a)', 'PASS: USE parameter rename baseline, 11 adapter and 8 runtime mutations'

contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
