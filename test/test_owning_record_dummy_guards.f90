! SPDX-License-Identifier: MIT
program test_owning_record_dummy_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: cell'//nl//'integer :: month, spare'//nl//'end type'//nl// &
        'type :: series'//nl//'type(cell),allocatable :: dates(:)'//nl//'end type'//nl// &
        'type :: other_series'//nl//'type(cell),allocatable :: dates(:)'//nl//'end type'//nl// &
        'type :: wrapper'//nl//'type(series),allocatable :: dd(:)'//nl//'end type'//nl// &
        'contains'//nl//'integer function read_month(view) result(answer)'//nl// &
        'type(series),intent(in) :: view(:)'//nl//'answer=0'//nl// &
        'if (size(view)/=2.or.lbound(view,1)/=1) return'//nl// &
        'if (.not.allocated(view(1)%dates)) return'//nl// &
        'if (allocated(view(2)%dates)) return'//nl// &
        'if (size(view(1)%dates)/=2) return'//nl// &
        'answer=view(1)%dates(2)%month'//nl// &
        'end function'//nl// &
        'integer function forwarded(pass) result(answer)'//nl//'type(series),intent(in) :: pass(:)'//nl// &
        'answer=read_month(pass)'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'type(wrapper) :: box'//nl//'type(wrapper) :: cold'//nl// &
        'integer :: n'//nl//'allocate(box%dd(-3:-2))'//nl//'allocate(box%dd(-3)%dates(2:3))'//nl// &
        'box%dd(-3)%dates(2)%month=19'//nl//'n=forwarded(box%dd)'//nl// &
        'if (n/=19.or.lbound(box%dd,1)/=-3) error stop 1'//nl// &
        'box%dd(-3)%dates(2)%month=23'//nl//'n=read_month(box%dd)'//nl// &
        'if (n/=23) error stop 2'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,box,cold,other,entry,forward,view,pass,actual,owner,leaf,child,outer,store_pc,zero_root,answer_pc
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'read-only forwarding remaps owner bounds and retains independent child definitions')

    box=0;cold=0;other=0;entry=0;forward=0;store_pc=0;zero_root=0;answer_pc=0
    do k=1,p%ns
        if(p%symbols(k)%name=='box')box=k
        if(p%symbols(k)%name=='cold')cold=k
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='other_series')other=ty_derived_base+k
    end do
    do k=1,p%ne
        if(p%expressions(k)%kind/=ex_user_call)cycle
        select case(p%procedures(p%expressions(k)%symbol)%name)
        case('forwarded');entry=k
        case('read_month')
            if(p%expressions(k)%scope>0)forward=k
        end select
    end do
    do k=1,p%nc
        if(p%code(k)%op==op_assign_record_component_field.and.store_pc==0)store_pc=k
        if(p%code(k)%op==op_assign.and.p%code(k)%line==23)answer_pc=k
        if(p%code(k)%op==op_assign.and.p%code(k)%line==18)zero_root=p%code(k)%a
    end do
    call expect(min(box,cold,other,entry,forward,store_pc,zero_root,answer_pc)>0,'locate association and child field accesses')
    pass=p%procedures(p%expressions(entry)%symbol)%args(1)
    view=p%procedures(p%expressions(forward)%symbol)%args(1)
    actual=p%expressions(entry)%args(1)
    owner=p%expressions(actual)%left
    leaf=p%code(answer_pc)%a
    child=p%expressions(p%expressions(leaf)%left)%left
    outer=p%expressions(child)%left
    call expect(p%expressions(actual)%kind==ex_component.and.p%expressions(owner)%symbol==box.and. &
        p%expressions(outer)%kind==ex_element,'whole private owner component to a rebased readonly dummy')

    do trial=1,21
        bad=p
        select case(trial)
        case(1); bad%symbols(view)%typ=other
        case(2); bad%symbols(pass)%is_allocatable=.true.
        case(3); bad%symbols(view)%is_pointer=.true.
        case(4); bad%symbols(view)%is_target=.true.
        case(5); bad%symbols(view)%is_optional=.true.
        case(6); bad%symbols(view)%dummy_intent=2
        case(7); bad%symbols(pass)%dummy_intent=3
        case(8); bad%symbols(view)%rank=2
        case(9); bad%symbols(box)%is_target=.true.
        case(10); bad%expressions(actual)%rank=0
        case(11); bad%expressions(actual)%typ=other
        case(12); bad%expressions(actual)%left=actual
        case(13); bad%expressions(child)%left=child
        case(14); bad%expressions(outer)%symbol=box
        case(15); bad%symbols(pass)%lower_bound=-3_int64
        case(16); bad%expressions(owner)%symbol=cold ! Valid schema, but no allocation of cold%dd.
        case(17)
            bad%code(answer_pc)%op=op_assign_record_component_field
            bad%code(answer_pc)%symbol=view
            bad%code(answer_pc)%a=zero_root
            bad%code(answer_pc)%b=leaf
        case(18); bad%expressions(leaf)%symbol=2 ! Sibling leaf is undefined.
        case(19); bad%code(store_pc)%b=0 ! No forged leaf metadata should be dereferenced.
        case(20); bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(21); bad%expressions(child)%column=bad%expressions(child)%column+1
        end select
        if(trial/=18)then
            d=diagnostic_t();call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter rejects malformed owner/loan metadata or wrong source occurrence')
        end if
        if(trial>=20)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed loan, undefined leaf, or write')
        if(trial==18)then
            call expect(allocated(d%message),'definedness is diagnosed')
            call expect(index(d%message,'uninitialized')>0.or.index(d%message,'undefined')>0, &
                'read-only loan retains per-component definedness')
        end if
    end do
    print '(a)', 'PASS: owning-record readonly dummy baseline, 20 adapter and 19 runtime mutations'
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
