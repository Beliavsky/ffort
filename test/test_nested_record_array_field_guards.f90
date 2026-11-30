! SPDX-License-Identifier: MIT
program test_nested_record_array_field_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module model'//nl//'implicit none'//nl// &
        'type :: date_rec'//nl//'integer :: month=1, day=2'//nl//'end type'//nl// &
        'type :: stamp'//nl//'type(date_rec) :: date, alternate'//nl//'end type'//nl// &
        'type :: shelf'//nl//'type(stamp), allocatable :: xx(:)'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use model'//nl//'implicit none'//nl//'type(shelf) :: dates'//nl//'integer :: i, n'//nl// &
        'i=0'//nl//'allocate(dates%xx(-1:1))'//nl//'dates%xx(i)%date%month=7'//nl// &
        'n=dates%xx(i)%date%month'//nl//'if (n/=7) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,store,field,mid,elem,whole,base,idx,leaf_schema,stamp_schema,owner_schema
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'runtime stores and reads selected nested leaf')
    pc=0;field=0;leaf_schema=0;stamp_schema=0;owner_schema=0
    do j=1,p%nc
        if(p%code(j)%op==op_assign_record_component_field)pc=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_component.or.p%expressions(j)%left<=0)cycle
        mid=p%expressions(j)%left
        if(p%expressions(mid)%kind/=ex_component.or.p%expressions(mid)%left<=0)cycle
        if(p%expressions(p%expressions(mid)%left)%kind==ex_component_element)field=j
    end do
    do j=1,p%nt
        if(p%derived_types(j)%name=='date_rec')leaf_schema=j
        if(p%derived_types(j)%name=='stamp')stamp_schema=j
        if(p%derived_types(j)%name=='shelf')owner_schema=j
    end do
    call expect(min(pc,field,leaf_schema,stamp_schema,owner_schema)>0,'locate schemas and field operations')
    store=p%code(pc)%b;mid=p%expressions(field)%left;elem=p%expressions(mid)%left
    whole=p%expressions(elem)%left;base=p%expressions(whole)%left;idx=p%expressions(elem)%right
    do trial=1,18
        bad=p
        select case(trial)
        case(1); bad%expressions(field)%symbol=p%derived_types(leaf_schema)%ncomponents+1
        case(2); bad%expressions(field)%left=field
        case(3); bad%expressions(field)%rank=1
        case(4); bad%expressions(mid)%left=mid
        case(5); bad%expressions(mid)%right=base
        case(6); bad%expressions(elem)%right=elem
        case(7); bad%expressions(elem)%third=idx
        case(8); bad%expressions(idx)%scope=1
        case(9); bad%derived_types(stamp_schema)%component_types(1)=ty_derived_base+owner_schema
        case(10); bad%derived_types(stamp_schema)%component_allocatable(1)=.true.
        case(11); bad%derived_types(owner_schema)%component_allocatable(1)=.false.
        case(12); bad%derived_types(owner_schema)%component_ranks(1)=2
        case(13); bad%symbols(p%expressions(base)%symbol)%is_pointer=.true.
        case(14); bad%code(pc)%target=pc
        case(15); bad%expressions(store)%parenthesized=.true.
        case(16); bad%expressions(mid)%symbol=2 ! Same schema, but wrong source field.
        case(17); bad%expressions(field)%symbol=2 ! Same type and kind, wrong source leaf.
        case(18); bad%expressions(field)%column=bad%expressions(field)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed or wrong-source field path')
        if(trial>=16)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed nested array metadata')
    end do
    print '(a)', 'PASS: nested record-array field baseline, 18 adapter and 15 runtime mutations'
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
