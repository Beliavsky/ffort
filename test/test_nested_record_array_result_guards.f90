! SPDX-License-Identifier: MIT
program test_nested_record_array_result_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: payload'//nl//'integer :: num'//nl//'real(8) :: mark=7.25_8'//nl//'end type'//nl// &
        'type :: cell'//nl//'type(payload) :: date'//nl//'end type'//nl// &
        'type :: other'//nl//'type(payload) :: date'//nl//'end type'//nl// &
        'contains'//nl//'function make(n,b) result(generated)'//nl// &
        'integer,intent(in) :: n,b'//nl//'type(cell),allocatable :: generated(:)'//nl// &
        'integer :: i'//nl//'allocate(generated(-5:n-6))'//nl//'do i=-5,n-6'//nl// &
        'generated(i)%date%num=b+i+6'//nl//'end do'//nl//'end function'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(cell),allocatable :: rows(:)'//nl//'type(cell),allocatable :: copy(:)'//nl// &
        'allocate(rows(-3:-2))'//nl//'rows=make(2,10)'//nl// &
        'if (lbound(rows,1)/=-3.or.rows(-3)%date%num/=11.or.rows(-2)%date%mark/=7.25_8) error stop 1'//nl// &
        'copy=make(2,20)'//nl// &
        'if (copy(lbound(copy,1))%date%num/=21.or.rows(-2)%date%num/=12) error stop 2'//nl// &
        'rows=make(0,0)'//nl//'if (.not.allocated(rows).or.size(rows)/=0) error stop 3'//nl// &
        'rows=make(3,30)'//nl// &
        'if (size(rows)/=3.or.rows(ubound(rows,1))%date%num/=33.or.copy(lbound(copy,1))%date%num/=21) error stop 4'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,f,r,x,root,nroot,pc,store,other,rows,copy,leaf,base_type,payload_type
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'zero and resized results, same-extent lower bounds, and lifetime after subsequent calls')

    pc=0;store=0;other=0;rows=0;copy=0;base_type=0;payload_type=0
    do k=1,p%nt
        if(p%derived_types(k)%name=='other')other=ty_derived_base+k
        if(p%derived_types(k)%name=='cell')base_type=k
        if(p%derived_types(k)%name=='payload')payload_type=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='rows')rows=k
        if(p%symbols(k)%name=='copy')copy=k
    end do
    do k=1,p%nc
        if(p%code(k)%op==op_assign_record_component_field)store=k
        if(p%code(k)%op==op_assign.and.p%code(k)%symbol==rows.and.pc==0)pc=k
    end do
    call expect(min(pc,store,other,rows,copy,base_type,payload_type)>0, &
        'locate result, consumer, and matching-layout alternate type')
    root=p%code(pc)%a
    call expect(root>0.and.p%expressions(root)%kind==ex_user_call,'RHS is a whole function result')
    f=p%expressions(root)%symbol;r=p%procedures(f)%result_symbol
    x=p%procedures(f)%args(1);nroot=p%expressions(root)%args(1)
    call expect(p%symbols(r)%is_allocatable.and.p%symbols(r)%rank==1,'allocatable rank-one result declaration')

    leaf=p%code(store)%b
    call expect(leaf>0.and.p%expressions(leaf)%kind==ex_component,'nested packed leaf write')
    do trial=1,24
        bad=p
        select case(trial)
        case(1); bad%symbols(r)%typ=other
        case(2); bad%symbols(r)%rank=2
        case(3); bad%symbols(r)%is_allocatable=.false.
        case(4); bad%symbols(r)%is_pointer=.true.
        case(5); bad%symbols(r)%is_target=.true.
        case(6); bad%procedures(f)%result_symbol=x
        case(7); bad%symbols(rows)%typ=other
        case(8); bad%symbols(rows)%rank=0
        case(9); bad%symbols(rows)%is_allocatable=.false.
        case(10); bad%expressions(root)%typ=other
        case(11); bad%expressions(root)%rank=0
        case(12); bad%expressions(root)%symbol=p%np+1
        case(13); bad%code(pc)%c=root
        case(14)
            bad%code(pc)%op=op_print
            bad%code(pc)%a=0
            bad%code(pc)%symbol=0
            bad%code(pc)%items=[root]
        case(15)
            ! Writing the sibling leaves the first required leaf undefined.
            bad%expressions(leaf)%symbol=2
            bad%expressions(leaf)%typ=ty_real
            bad%expressions(leaf)%real_kind=8
        case(16); bad%expressions(nroot)%value%i=int(max_array_elements,int64)+1_int64
        case(17); bad%code(pc)%symbol=copy ! Same nominal type and layout but the wrong occurrence.
        case(18); bad%expressions(root)%column=bad%expressions(root)%column+1
        case(19); bad%code(pc)%a=0
        case(20); bad%derived_types(base_type)%component_types(1)=ty_derived_base+base_type
        case(21); bad%derived_types(base_type)%component_allocatable(1)=.true.
        case(22); bad%derived_types(payload_type)%component_kinds(2)=3
        case(23); bad%expressions(leaf)%real_kind=8
        case(24); bad%derived_types(payload_type)%component_ranks(1)=1
        end select
        if(trial/=15.and.trial/=16)then
            d=diagnostic_t();call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter rejects malformed result declaration, assignment, or occurrence')
        end if
        if(trial==17.or.trial==18)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed, undefined, or over-budget result')
        if(trial==15)then
            call expect(allocated(d%message),'undefined component diagnostics')
            call expect(index(d%message,'undefined')>0.or.index(d%message,'uninitialized')>0, &
                'undefined nested leaf is not fabricated during result transfer')
        end if
        if(trial==16)then
            call expect(allocated(d%message),'oversized result diagnostics')
            call expect(index(d%message,'limit')>0.or.index(d%message,'extent')>0, &
                'result extent exceeds a bounded allocation limit')
        end if
    end do
    print '(a)', 'PASS: nested record array result baseline, 22 adapter and 22 runtime mutations'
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
