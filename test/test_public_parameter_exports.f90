! SPDX-License-Identifier: MIT
program test_public_parameter_exports
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none

    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module origin'//nl// &
        'private'//nl//'integer, parameter, public :: dp=8, same=8'//nl// &
        "character(*), parameter, public :: word='sealed'"//nl//'end module'//nl// &
        'module facade'//nl//'use origin, only: dp,word,same'//nl// &
        'private'//nl//'public :: dp,word'//nl//'end module'//nl// &
        'program demo'//nl//'use facade, only: dp,word'//nl// &
        'real(dp) :: x'//nl//'x=2.0_dp'//nl// &
        "if (kind(x)/=8.or.x/=2.0_8.or.word/='sealed') error stop 1"//nl//'end program'
    type(program_t)::base,bad
    type(diagnostic_t)::d
    integer::j,trial,dp,same,word

    trial=0;dp=0;same=0;word=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'parse source')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'verify source')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'execute source')
    do j=1,base%ns
        if(base%symbols(j)%scope/=-1)cycle
        select case(base%symbols(j)%name)
        case('dp');dp=j
        case('same');same=j
        case('word');word=j
        end select
    end do
    call expect(min(dp,same,word)>0,'all original symbols retained')
    call expect(allocated(base%public_parameter_symbols),'export table exists')
    call expect(all(base%public_parameter_symbols(1:2,2)==[dp,word]),'export declaration identity')
    call expect(all(base%n_public_parameter_symbols(1:2)==[0,2]),'exact number of explicit exports')
    call expect(valid_public_parameter_exports(base),'valid original table')
    call expect(module_symbol_visible(base,dp,0).and..not.module_symbol_visible(base,same,0), &
                'main only sees explicitly exported original')

    do trial=1,20
        bad=base
        select case(trial)
        case(1); bad%public_parameter_symbols(1,2)=same
        case(2)
            ! An otherwise legal extra public export lacks an AST PUBLIC item.
            bad%public_parameter_symbols(3,2)=same
            bad%n_public_parameter_symbols(2)=3
        case(3)
            ! Suppress one export that is present in source.
            bad%public_parameter_symbols(2,2)=0
            bad%n_public_parameter_symbols(2)=1
        case(4); bad%public_parameter_symbols(2,2)=dp
        case(5); bad%public_parameter_symbols(1,2)=0
        case(6); bad%public_parameter_symbols(1,2)=base%ns+1
        case(7); bad%public_parameter_symbols(1,2)=-1
        case(8); bad%symbols(dp)%is_public=.false.
        case(9); bad%symbols(dp)%is_parameter=.false.
        case(10); bad%symbols(dp)%is_intrinsic=.true.
        case(11); bad%symbols(word)%is_pointer=.true.
        case(12); bad%symbols(word)%character_len=5
        case(13); bad%symbols(dp)%scope=-2
        case(14); bad%only_names(1,1)='same'
        case(15); bad%use_only(1)=.false.
        case(16); bad%use_scopes(1)=0
        case(17)
            deallocate(bad%public_parameter_symbols)
            allocate(bad%public_parameter_symbols(1,1),source=0)
        case(18); bad%public_parameter_symbols(3,2)=same
        case(19); bad%n_public_parameter_symbols(2)=-1
        case(20); bad%public_parameter_symbols(1,3)=dp
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged visibility')
        if(trial<=3)cycle ! Explicit source export attestation belongs to the adapter.
        call expect(.not.valid_public_parameter_exports(bad),'shared metadata proof rejects mutation')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed export metadata before executing')
    end do
    print '(a)', 'PASS: original declaration identity, 20 adapter and 17 runtime mutations'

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
