! SPDX-License-Identifier: MIT
program test_nested_record_parameter_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module model'//nl//'implicit none'//nl// &
        'type :: day_rec'//nl//'integer :: day, month'//nl//'end type'//nl// &
        'type :: unrelated'//nl//'integer :: day, month'//nl//'end type'//nl// &
        'type :: stamp'//nl//'type(day_rec) :: date'//nl//'end type'//nl// &
        'type(day_rec), parameter :: epoch=day_rec(17,6)'//nl// &
        'type(unrelated), parameter :: impostor=unrelated(17,6)'//nl// &
        'type(stamp), parameter :: first=stamp(epoch)'//nl// &
        'type(stamp), parameter :: later=stamp(epoch)'//nl// &
        'type(stamp), parameter :: copied=first'//nl//'end module'//nl// &
        'program p'//nl//'use model'//nl//'implicit none'//nl//'type(stamp) :: mutable'//nl// &
        'integer :: n'//nl//'mutable%date%day=88'//nl//'n=first%date%day'//nl// &
        'if (mutable%date%day/=88.or.n/=17.or.later%date%day/=17.or.copied%date%month/=6) error stop 1'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,first,epoch,later,copied,impostor,other,root,child,alias,second_root,second_child, &
        pc,store,mid,base,read_leaf
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'immutable nested reads (named child and parent alias)')

    first=0;epoch=0;later=0;copied=0;impostor=0;other=0;pc=0;read_leaf=0
    do k=1,p%ns
        select case(p%symbols(k)%name)
        case('first');first=k
        case('epoch');epoch=k
        case('later');later=k
        case('copied');copied=k
        case('impostor');impostor=k
        end select
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='unrelated')other=ty_derived_base+k
    end do
    do k=1,p%nc
        if(p%code(k)%op==op_assign_record_component_field)pc=k
        if(p%code(k)%op==op_assign.and.p%code(k)%line==24)read_leaf=p%code(k)%a
    end do
    call expect(min(first,epoch,later,copied,impostor,other,pc,read_leaf)>0,'locate cached constants and nested access')
    root=p%symbols(first)%initializer_expr;alias=p%symbols(copied)%initializer_expr
    second_root=p%symbols(later)%initializer_expr
    call expect(min(root,alias,second_root)>0,'locate initializers')
    child=p%expressions(root)%args(1);second_child=p%expressions(second_root)%args(1)
    store=p%code(pc)%b;mid=p%expressions(store)%left;base=p%expressions(mid)%left
    call expect(p%expressions(child)%kind==ex_variable.and.p%expressions(second_child)%kind==ex_variable, &
        'constructor arguments name prior same-type parameters')
    call expect(allocated(p%symbols(first)%constant_value%record),'scalar outer storage')
    call expect(allocated(p%symbols(first)%constant_value%record%components(1)%nested),'independent inline child cache')

    do trial=1,22
        bad=p
        select case(trial)
        case(1)
            bad%expressions(child)%typ=other
            bad%expressions(child)%symbol=impostor
        case(2); bad%expressions(second_child)%typ=other
        case(3); bad%symbols(epoch)%is_parameter=.false.
        case(4); bad%expressions(child)%symbol=first
        case(5); bad%expressions(root)%args(1)=root
        case(6); bad%expressions(child)%scope=0
        case(7); bad%symbols(epoch)%parameter_ready=.false.
        case(8); bad%expressions(alias)%symbol=copied
        case(9); bad%symbols(first)%constant_value%record%components(1)%nested%bits(1)=18_int64
        case(10); bad%symbols(first)%constant_value%record%components(1)%nested%flags(1)=.false.
        case(11); bad%symbols(first)%constant_value%record%components(1)%nested%flags(16)=.true.
        case(12); deallocate(bad%symbols(first)%constant_value%record%components(1)%nested)
        case(13); allocate(bad%symbols(first)%constant_value%record%components(1)%array)
        case(14); bad%symbols(first)%constant_value%record%components(1)%tag=other
        case(15)
            bad%code(pc)%symbol=first
            bad%expressions(base)%symbol=first
        case(16); bad%expressions(read_leaf)%left=read_leaf
        case(17); bad%expressions(root)%args(1)=p%symbols(epoch)%initializer_expr
        case(18); bad%symbols(first)%constant_value%record%component_defined(1)=.false.
        case(19); bad%expressions(read_leaf)%scope=1
        case(20); bad%expressions(child)%column=bad%expressions(child)%column+1
        case(21); bad%expressions(second_root)%args(1)=child
        case(22); bad%expressions(read_leaf)%symbol=2 ! Valid sibling in the same type, wrong leaf occurrence.
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged nested constant or source occurrence')
        if(trial>=20)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects forged nested constant or parameter write')
    end do
    print '(a)', 'PASS: nested named constant baseline, 22 adapter and 19 runtime mutations'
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
