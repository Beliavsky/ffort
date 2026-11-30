! SPDX-License-Identifier: MIT
program test_host_matrix_actual
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module model'//nl//'implicit none'//nl// &
        'interface inspect'//nl//'module procedure check8'//nl//'end interface'//nl//'contains'//nl// &
        'subroutine check8(x,expected)'//nl//'real(8),intent(in) :: x(:,:)'//nl// &
        'real(8),intent(in) :: expected'//nl// &
        'if(size(x,1)/=2.or.size(x,2)/=3) error stop 1'//nl// &
        'if(lbound(x,1)/=1.or.lbound(x,2)/=1.or.sum(x)/=expected) error stop 2'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use model'//nl//'implicit none'//nl// &
        'real(8),allocatable :: matrix(:,:)'//nl//'real(8),allocatable :: alternate(:,:)'//nl// &
        'real(8),allocatable :: dormant(:,:)'//nl//'allocate(matrix(-2:-1,4:6),alternate(2,3))'//nl// &
        'matrix=3.0_8'//nl//'alternate=3.0_8'//nl//'call work()'//nl// &
        'if(lbound(matrix,1)/=-2.or.lbound(matrix,2)/=4.or.matrix(-2,4)/=3.0_8) error stop 3'//nl// &
        'contains'//nl//'subroutine work()'//nl//'call inspect(expected=18.0_8,x=matrix)'//nl// &
        'end subroutine'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,pc,proc,dummy,actual,owner,alternate,dormant
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'producer lowers exact host generic call')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'adapter attests reversed keywords and native association')
    call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'execute live matrix, rebase dummy, preserve owner')
    pc=0;alternate=0;dormant=0
    do k=1,p%nc
        if(p%code(k)%op==op_call.and.p%code(k)%generic_id>0)pc=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='alternate')alternate=k
        if(p%symbols(k)%name=='dormant')dormant=k
    end do
    call expect(min(pc,alternate,dormant)>0,'locate canonical slot and sibling owner symbols')
    proc=p%code(pc)%symbol;dummy=p%procedures(proc)%args(1)
    actual=p%code(pc)%items(1);owner=p%expressions(actual)%symbol
    do trial=1,18
        bad=p
        select case(trial)
        case(1); bad%symbols(owner)%is_target=.true.
        case(2); bad%symbols(owner)%is_allocatable=.false.
        case(3); bad%symbols(owner)%rank=1
        case(4); bad%symbols(dummy)%dummy_intent=3
        case(5); bad%symbols(dummy)%is_allocatable=.true.
        case(6); bad%symbols(dummy)%is_optional=.true.
        case(7); bad%symbols(dummy)%real_kind=4
        case(8); bad%expressions(actual)%scope=0
        case(9); bad%expressions(actual)%dims(2)=0_int64
        case(10); bad%expressions(actual)%parenthesized=.true.
        case(11); bad%code(pc)%items(1)=p%ne+1
        case(12); bad%code(pc)%items=[p%code(pc)%items(2),actual]
        case(13); bad%code(pc)%scope=0
        case(14); bad%code(pc)%generic_id=p%ng+1
        case(15); bad%expressions(actual)%symbol=dormant
        case(16); bad%expressions(actual)%symbol=alternate ! Same type/shape/data, wrong textual binding.
        case(17); bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(18); bad%code(pc)%items(1)=0
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed association or wrong physical source occurrence')
        if(trial==16.or.trial==17)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime refuses unsafe snapshot or invalid slot')
        if(trial==15)then
            call expect(allocated(d%message),'unallocated host diagnostic')
            call expect(index(d%message,'unallocated main-host matrix actual')>0,'unallocated actual before entry')
        end if
    end do
    print '(a)','PASS: direct main-host matrix, 18 adapter and 16 runtime guards'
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
