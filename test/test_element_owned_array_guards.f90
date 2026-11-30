! SPDX-License-Identifier: MIT
program test_element_owned_array_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module model'//nl//'implicit none'//nl// &
        'type :: cell'//nl//'integer :: month=1, day=2'//nl//'end type'//nl// &
        'type :: child_rec'//nl//'type(cell), allocatable :: vals(:)'//nl//'end type'//nl// &
        'type :: wrapper'//nl//'type(child_rec), allocatable :: xx(:)'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use model'//nl//'implicit none'//nl//'type(wrapper) :: box'//nl//'integer :: i,j,n'//nl// &
        'i=0'//nl//'j=2'//nl//'allocate(box%xx(-1:1))'//nl// &
        'allocate(box%xx(i)%vals(2:4))'//nl//'allocate(box%xx(1)%vals(2:2))'//nl// &
        'box%xx(i)%vals(j)%month=17'//nl//'box%xx(1)%vals(j)%month=88'//nl// &
        'n=box%xx(i)%vals(j)%month'//nl//'if (n/=17.or.box%xx(1)%vals(j)%month/=88) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,pc,leaf,inner,child,element,array,base,par_idx,child_idx,owner_schema,child_schema
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'distinct parent elements own separate child allocations')
    pc=0;leaf=0;owner_schema=0;child_schema=0
    do k=1,p%nc
        if(p%code(k)%op==58.and.pc==0)pc=k ! First element-owned child allocation.
    end do
    do k=1,p%ne
        if(p%expressions(k)%line/=25.or.p%expressions(k)%kind/=ex_component)cycle
        if(p%expressions(k)%typ==ty_integer)leaf=k
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='wrapper')owner_schema=k
        if(p%derived_types(k)%name=='child_rec')child_schema=k
    end do
    call expect(min(pc,leaf,owner_schema,child_schema)>0,'locate allocation, read and types')
    inner=p%expressions(leaf)%left;child=p%expressions(inner)%left;element=p%expressions(child)%left
    array=p%expressions(element)%left;base=p%expressions(array)%left
    par_idx=p%expressions(element)%right;child_idx=p%expressions(inner)%right
    do trial=1,18
        bad=p
        select case(trial)
        case(1); bad%expressions(child)%symbol=p%derived_types(child_schema)%ncomponents+1
        case(2); bad%expressions(child)%left=child
        case(3); bad%expressions(child)%rank=2
        case(4); bad%expressions(element)%left=element
        case(5); bad%expressions(element)%right=element
        case(6); bad%expressions(element)%third=par_idx
        case(7); bad%expressions(inner)%right=inner
        case(8); bad%expressions(inner)%third=child_idx
        case(9); bad%expressions(par_idx)%scope=1
        case(10); bad%expressions(child_idx)%scope=1
        case(11); bad%derived_types(owner_schema)%component_ranks(1)=2
        case(12); bad%derived_types(child_schema)%component_allocatable(1)=.false.
        case(13); bad%symbols(p%expressions(base)%symbol)%is_pointer=.true.
        case(14); bad%code(pc)%target=pc
        case(15); bad%code(pc)%format='(a)'
        case(16); bad%derived_types(owner_schema)%component_types(1)=ty_derived_base+owner_schema
        case(17); bad%expressions(leaf)%symbol=2 ! Other valid member, wrong occurrence.
        case(18); bad%expressions(leaf)%column=bad%expressions(leaf)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed or wrong-source component path')
        if(trial>=17)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed component or allocation metadata')
    end do
    print '(a)', 'PASS: element-owned child allocation baseline, 18 adapter and 16 runtime mutations'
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
