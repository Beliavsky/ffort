! SPDX-License-Identifier: MIT
program test_record_component_field_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module dates'//nl//'implicit none'//nl// &
        'type :: day_rec'//nl//'integer :: year=2000, day=1'//nl//'end type'//nl// &
        'type :: bucket'//nl//'type(day_rec), allocatable :: items(:)'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use dates'//nl//'implicit none'//nl//'type(bucket) :: v'//nl//'integer :: i, value'//nl// &
        'i=2'//nl//'allocate(v%items(1:3))'//nl//'v%items(i)%day=17'//nl//'value=v%items(i)%day'//nl// &
        'if (value/=17) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,field,elem,whole,base,plain,outer
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'runtime stores and reads selected record field')
    pc=0;field=0;plain=0;outer=0
    do j=1,p%nc
        if(p%code(j)%op==op_assign_record_component_field)pc=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_component.or.p%expressions(j)%left<=0)cycle
        if(p%expressions(p%expressions(j)%left)%kind==ex_component_element)field=j
    end do
    do j=1,p%nt
        if(p%derived_types(j)%name=='day_rec')plain=j
        if(p%derived_types(j)%name=='bucket')outer=j
    end do
    call expect(min(pc,field,plain,outer)>0,'locate type declarations and record field operations')
    elem=p%expressions(field)%left
    whole=p%expressions(elem)%left
    base=p%expressions(whole)%left
    do trial=1,14
        bad=p
        select case(trial)
        case(1); bad%expressions(field)%symbol=p%derived_types(plain)%ncomponents+1
        case(2); bad%expressions(field)%left=field
        case(3); bad%expressions(field)%rank=1
        case(4); bad%expressions(elem)%right=elem
        case(5); bad%expressions(elem)%third=p%expressions(elem)%right
        case(6); bad%derived_types(plain)%component_ranks(1)=1
        case(7); bad%derived_types(plain)%component_types(1)=ty_derived_base+outer
        case(8); bad%derived_types(outer)%component_allocatable(1)=.false.
        case(9); bad%expressions(whole)%typ=ty_derived_base+outer
        case(10); bad%symbols(p%expressions(base)%symbol)%is_pointer=.true.
        case(11); bad%code(pc)%target=pc
        case(12); bad%code(pc)%a=0
        case(13); bad%expressions(field)%symbol=1 ! Another valid field, but not the source field.
        case(14); bad%expressions(field)%column=bad%expressions(field)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged shape or source binding')
        if(trial>=13)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed metadata')
    end do
    print '(a)', 'PASS: record component field baseline, 14 adapter and 12 runtime mutations'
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
