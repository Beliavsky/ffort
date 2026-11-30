! SPDX-License-Identifier: MIT
program test_optional_record_input
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: stamp'//nl//'integer :: month=0'//nl//'end type'//nl// &
        'type :: clone'//nl//'integer :: month=0'//nl//'end type'//nl// &
        'contains'//nl//'integer function choose(def,opt) result(answer)'//nl// &
        'type(stamp),intent(in) :: def(:)'//nl//'type(stamp),intent(in),optional :: opt(:)'//nl// &
        'answer=inspect(def)'//nl//'if(present(opt)) answer=inspect(opt)'//nl//'end function'//nl// &
        'integer function inspect(x) result(answer)'//nl//'type(stamp),intent(in) :: x(:)'//nl// &
        'answer=-1'//nl//'if(size(x)>0) answer=x(1)%month'//nl//'end function'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(stamp),allocatable :: def(:)'//nl//'type(stamp),allocatable :: values(:)'//nl// &
        'type(clone),allocatable :: cold(:)'//nl//'integer :: n'//nl//'allocate(def(-3:-3))'//nl// &
        'def(-3)%month=41'//nl//'n=choose(def)'//nl//'if(n/=41) error stop 1'//nl// &
        'n=choose(def,values)'//nl//'if(n/=41) error stop 2'//nl// &
        'allocate(values(7:6))'//nl//'n=choose(def,values)'//nl//'if(n/=-1) error stop 3'//nl// &
        'deallocate(values)'//nl//'allocate(values(7:7))'//nl//'values(7)%month=77'//nl// &
        'n=choose(opt=values,def=def)'//nl//'if(n/=77.or.lbound(values,1)/=7) error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,proc,req,opt,clone,absent,occupied,unallocated,actual,def_root,fwd,present_test, &
        cold,main_store,write_root
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'omission, dynamic absence, zero SIZE, rebased nonempty and current-frame readonly forwarding')

    proc=0;clone=0;absent=0;occupied=0;unallocated=0;fwd=0;present_test=0;cold=0;main_store=0;write_root=0
    do k=1,p%np
        if(p%procedures(k)%name=='choose')proc=k
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='clone')clone=ty_derived_base+k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='cold')cold=k
    end do
    do k=1,p%ne
        if(p%expressions(k)%kind==ex_user_call)then
            if(p%expressions(k)%symbol==proc)then
                if(p%expressions(k)%args(2)==0)then
                    absent=k
                else
                    occupied=k
                    if(unallocated==0)unallocated=k
                end if
            else if(p%expressions(k)%scope==proc)then
                fwd=k
            end if
        else if(p%expressions(k)%kind==ex_call.and.p%expressions(k)%op=='present')then
            present_test=k
        end if
    end do
    do k=1,p%nc
        if(p%code(k)%op==op_assign.and.p%code(k)%scope==proc.and.main_store==0)main_store=k
        if(p%code(k)%op==op_assign.and.p%code(k)%scope==0.and.p%code(k)%component/=0)write_root=p%code(k)%a
    end do
    call expect(min(proc,clone,absent,occupied,unallocated,fwd,present_test,cold,main_store,write_root)>0, &
        'locate omitted/present calls and forward/guard roots')
    req=p%procedures(proc)%args(1);opt=p%procedures(proc)%args(2)
    actual=p%expressions(occupied)%args(2);def_root=p%expressions(occupied)%args(1)
    call expect(.not.p%symbols(req)%is_optional.and.p%symbols(opt)%is_optional,'exact optional membership')

    do trial=1,22
        bad=p
        select case(trial)
        case(1); bad%symbols(opt)%rank=2
        case(2); bad%symbols(opt)%is_allocatable=.true.
        case(3); bad%symbols(opt)%is_pointer=.true.
        case(4); bad%symbols(opt)%is_target=.true.
        case(5); bad%symbols(opt)%dummy_intent=2
        case(6); bad%symbols(opt)%is_optional=.false. ! A zero root may no longer stand in for the required argument.
        case(7); bad%symbols(opt)%lower_bound=-3_int64
        case(8); bad%symbols(opt)%upper_bound=1_int64
        case(9); bad%symbols(opt)%typ=clone
        case(10); bad%expressions(absent)%args(1)=0
        case(11); bad%expressions(absent)%args(2)=-1
        case(12); bad%expressions(absent)%args(2)=p%ne+1
        case(13); bad%expressions(actual)%rank=0
        case(14)
            bad%expressions(actual)%symbol=cold
            bad%expressions(actual)%typ=clone
        case(15); bad%expressions(p%expressions(unallocated)%args(2))%rank=0
        case(16); bad%expressions(present_test)%args(1)=p%expressions(fwd)%args(1)+p%ne
        case(17); bad%expressions(present_test)%args(1)=def_root
        case(18); bad%expressions(actual)%column=bad%expressions(actual)%column+1 ! Source occurrence only.
        case(19)
            ! Deliver the current absent OPTIONAL directly to inspect before PRESENT can guard it.
            bad%code(main_store)%a=fwd
        case(20) ! No absence may originate from a fabricated dynamic shape cache.
            bad%expressions(p%expressions(unallocated)%args(2))%extent=0
        case(21)
            ! Forged write to scalar component of a readonly dummy.
            bad%code(main_store)%symbol=opt
            bad%code(main_store)%component=1
            bad%code(main_store)%a=write_root
        case(22); bad%expressions(actual)%kind=ex_section
        end select
        if(trial/=19)then
            d=diagnostic_t();call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter rejects malformed optional metadata or source presence')
        end if
        if(trial==18)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime independently rejects malformed or unsafe optional metadata')
        if(trial==19)then
            call expect(allocated(d%message),'absent required diagnostic')
            call expect(index(d%message,'absent')>0.and.index(d%message,'required')>0, &
                'forwarded omission traps before entering required procedure')
        end if
    end do
    print '(a)', 'PASS: optional flat record input, 21 adapter and 21 runtime mutations'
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
