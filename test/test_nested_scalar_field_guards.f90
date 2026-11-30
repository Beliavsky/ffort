! SPDX-License-Identifier: MIT
program test_nested_scalar_field_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module model'//nl//'implicit none'//nl// &
        'type :: day_rec'//nl//'integer :: year=2001, day=1'//nl//'end type'//nl// &
        'type :: stamp'//nl//'type(day_rec) :: date, alternate'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use model'//nl//'implicit none'//nl//'type(stamp) :: x'//nl//'integer :: n'//nl// &
        'x%date%day=17'//nl//'n=x%date%day'//nl//'if (n/=17) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,store,field,mid,base,outer,plain
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'runtime stores and reads scalar nested leaf')
    pc=0;field=0;outer=0;plain=0
    do j=1,p%nc
        if(p%code(j)%op==op_assign_record_component_field)pc=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_component.or.p%expressions(j)%left<=0)cycle
        if(p%expressions(p%expressions(j)%left)%kind==ex_component)field=j
    end do
    do j=1,p%nt
        if(p%derived_types(j)%name=='stamp')outer=j
        if(p%derived_types(j)%name=='day_rec')plain=j
    end do
    call expect(min(pc,field,outer,plain)>0,'locate nested types and executable leaf designators')
    store=p%code(pc)%b;mid=p%expressions(field)%left;base=p%expressions(mid)%left
    do trial=1,15
        bad=p
        select case(trial)
        case(1); bad%expressions(field)%symbol=p%derived_types(plain)%ncomponents+1
        case(2); bad%expressions(field)%left=field
        case(3); bad%expressions(field)%rank=1
        case(4); bad%expressions(mid)%left=mid
        case(5); bad%expressions(mid)%right=base
        case(6); bad%derived_types(plain)%component_ranks(1)=1
        case(7); bad%derived_types(outer)%component_types(1)=ty_derived_base+outer
        case(8); bad%derived_types(outer)%component_allocatable(1)=.true.
        case(9); bad%expressions(mid)%scope=1
        case(10); bad%symbols(p%expressions(base)%symbol)%is_pointer=.true.
        case(11); bad%code(pc)%target=pc
        case(12); bad%code(pc)%a=0
        case(13); bad%expressions(store)%parenthesized=.true.
        case(14); bad%expressions(mid)%symbol=2 ! Same nested type, wrong source field.
        case(15); bad%expressions(field)%column=bad%expressions(field)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed or wrong-source nested designator')
        if(trial>=14)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed nested metadata')
    end do
    print '(a)', 'PASS: nested scalar field baseline, 15 adapter and 13 runtime mutations'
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
