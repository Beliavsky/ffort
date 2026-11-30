! SPDX-License-Identifier: MIT
program test_assumed_shape_record_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module records'//nl//'implicit none'//nl// &
        'type :: row'//nl//'integer :: value, spare'//nl//'end type'//nl// &
        'type :: other'//nl//'integer :: value, spare'//nl//'end type'//nl// &
        'contains'//nl//'integer function inspect(x) result(answer)'//nl// &
        'type(row), intent(in) :: x(:)'//nl// &
        'answer=x(1)%value+x(2)%value'//nl// &
        'if (lbound(x,1)/=1.or.ubound(x,1)/=2) error stop 2'//nl// &
        'end function'//nl//'end module'//nl// &
        'program p'//nl//'use records'//nl//'implicit none'//nl//'type(row), allocatable :: rows(:)'//nl// &
        'type(row), allocatable :: inactive(:)'//nl//'integer :: n'//nl//'allocate(rows(-3:-2))'//nl//'rows(-3)%value=12'//nl//'rows(-2)%value=34'//nl// &
        'n=inspect(rows)'//nl//'if (n/=46.or.lbound(rows,1)/=-3) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,root,dummy,actual,other,rows,inactive,leaf,assign_pc,store_pc
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'read-only association remaps the dummy bounds and preserves ownership')
    root=0;rows=0;inactive=0;other=0;leaf=0;assign_pc=0;store_pc=0
    do k=1,p%ns
        if(p%symbols(k)%name=='rows')rows=k
        if(p%symbols(k)%name=='inactive')inactive=k
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='other')other=ty_derived_base+k
    end do
    do k=1,p%ne
        if(p%expressions(k)%kind==ex_user_call)then
            if(p%procedures(p%expressions(k)%symbol)%name=='inspect')root=k
        end if
        if(p%expressions(k)%kind==ex_component.and.p%expressions(k)%line==12.and.leaf==0)leaf=k
    end do
    do k=1,p%nc
        if(p%code(k)%op/=op_assign)cycle
        if(p%code(k)%line==12)assign_pc=k
        if(p%code(k)%line==23)store_pc=k
    end do
    call expect(min(root,rows,inactive,other,leaf,assign_pc,store_pc)>0,'locate association and component reads or writes')
    dummy=p%procedures(p%expressions(root)%symbol)%args(1)
    actual=p%expressions(root)%args(1)
    call expect(p%expressions(actual)%kind==ex_variable.and.p%expressions(actual)%symbol==rows.and. &
        p%symbols(dummy)%assumed_shape,'whole owner to an assumed-shape dummy')

    do trial=1,20
        bad=p
        select case(trial)
        case(1); bad%symbols(dummy)%typ=other
        case(2); bad%symbols(dummy)%is_allocatable=.true.
        case(3); bad%symbols(dummy)%is_pointer=.true.
        case(4); bad%symbols(dummy)%is_target=.true.
        case(5); bad%symbols(dummy)%is_optional=.true.
        case(6); bad%symbols(dummy)%dummy_intent=2
        case(7); bad%symbols(dummy)%dummy_intent=3
        case(8); bad%symbols(dummy)%rank=2
        case(9); bad%symbols(rows)%is_target=.true.
        case(10); bad%symbols(rows)%is_pointer=.true.
        case(11); bad%expressions(actual)%rank=0
        case(12); bad%expressions(actual)%typ=other
        case(13); bad%expressions(root)%args(1)=0
        case(14)
            bad%code(assign_pc)%symbol=dummy
            bad%code(assign_pc)%component=1
        case(15); bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(16); bad%expressions(leaf)%column=bad%expressions(leaf)%column+1
        case(17); bad%expressions(leaf)%symbol=2 ! Read the undefined sibling component through the loan.
        case(18); bad%code(store_pc)%component=2 ! Leave an actual leaf undefined before association.
        case(19); bad%symbols(dummy)%lower_bound=-3_int64
        case(20); bad%expressions(actual)%symbol=inactive ! No allocation backs this otherwise compatible actual.
        end select
        if(trial<=16.or.trial>=19)then
            d=diagnostic_t();call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter rejects malformed association metadata or a mismatched source occurrence')
        end if
        if(trial==15.or.trial==16)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        if(trial==5)then
            ! OPTIONAL is valid standalone runtime metadata for this flat
            ! record lane since checkpoint 198; only the mismatched source
            ! declaration must reject this mutation.
            call expect(d%code==0,'runtime permits the supported optional flat association')
            cycle
        end if
        call expect(d%code==2,'runtime rejects unsafe or undefined read-only record association')
        if(trial==17.or.trial==18)then
            call expect(allocated(d%message),'definedness is diagnosed')
            call expect(index(d%message,'uninitialized derived component')>0,'preserved per-component definedness')
        end if
    end do
    print '(a)', 'PASS: read-only assumed-shape record array baseline, 18 adapter guards, 17 runtime rejections and optional runtime acceptance'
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
