! SPDX-License-Identifier: MIT
program test_derived_parameter_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module dates'//nl//'implicit none'//nl// &
        'type :: date_t'//nl//'integer :: day, month'//nl//'end type'//nl// &
        'type :: same_shape'//nl//'integer :: day, month'//nl//'end type'//nl// &
        'integer, parameter :: first=17'//nl//'integer :: counter=17'//nl// &
        'type(date_t), parameter :: epoch=date_t(first,6)'//nl// &
        'type(date_t), parameter :: later=date_t(17,6)'//nl//'end module'//nl// &
        'program p'//nl//'use dates'//nl//'implicit none'//nl//'type(date_t) :: copy'//nl// &
        'copy=epoch'//nl//'copy%day=99'//nl// &
        'if (copy%day/=99.or.epoch%day/=17.or.later%day/=17) error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,epoch,later,first,counter,other,init,immutable_root,copy,whole_write,field_write
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source adapter')
    d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'module derived constant read and independent mutable copy')

    epoch=0;later=0;first=0;counter=0;other=0;copy=0;whole_write=0;field_write=0
    do k=1,p%ns
        select case(p%symbols(k)%name)
        case('epoch');epoch=k
        case('later');later=k
        case('first');first=k
        case('counter');counter=k
        case('copy');copy=k
        end select
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='same_shape')other=ty_derived_base+k
    end do
    call expect(min(epoch,later,first,counter,other,copy)>0,'locate declaration and nominal types')
    do k=1,p%nc
        if(p%code(k)%op/=op_assign.or.p%code(k)%symbol/=copy)cycle
        if(p%code(k)%line==18)whole_write=k
        if(p%code(k)%line==19)field_write=k
    end do
    init=p%symbols(epoch)%initializer_expr
    call expect(min(init,whole_write,field_write)>0,'locate initializer and assignments')
    call expect(p%expressions(init)%kind==ex_record.and.allocated(p%expressions(init)%args), &
        'initializer is a structure constructor')
    immutable_root=p%expressions(init)%args(1)

    call expect(allocated(p%symbols(epoch)%constant_value%record), &
        'record parameter has a scalar value cache')
    do trial=1,21
        bad=p
        select case(trial)
        case(1); bad%expressions(init)%typ=other ! Nominal identity, even with the same field layout.
        case(2); bad%symbols(epoch)%initializer_expr=0
        case(3); bad%expressions(init)%args(1)=init
        case(4); bad%expressions(immutable_root)%symbol=counter ! Mutable dependency/cache still identical.
        case(5); bad%symbols(first)%parameter_ready=.false.
        case(6); bad%symbols(epoch)%is_allocatable=.true.
        case(7); bad%symbols(epoch)%is_pointer=.true.
        case(8); bad%symbols(epoch)%is_dummy=.true.
        case(9); bad%symbols(epoch)%rank=1
        case(10); bad%symbols(epoch)%parameter_ready=.false.
        case(11); bad%code(whole_write)%symbol=epoch ! A forged whole write cannot overwrite a constant.
        case(12); bad%code(field_write)%symbol=epoch ! Nor can a component write.
        case(13); bad%symbols(epoch)%constant_value%record%components(1)%i=18_int64
        case(14); bad%symbols(epoch)%constant_value%record%components(1)%real_kind=8
        case(15); bad%symbols(epoch)%constant_value%record%component_defined(1)=.false.
        case(16); bad%symbols(epoch)%constant_value%record%components(1)%tag=ty_real
        case(17); bad%symbols(epoch)%constant_value%tag=other
        case(18); deallocate(bad%symbols(epoch)%constant_value%record)
        case(19); bad%symbols(epoch)%initializer_expr=p%symbols(later)%initializer_expr
        case(20); bad%expressions(immutable_root)%column=bad%expressions(immutable_root)%column+1
        case(21); bad%expressions(init)%column=bad%expressions(init)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed or wrong-source constant/assignment')
        if(trial>=19)cycle ! Wrong source occurrence can otherwise form a valid IR tree.
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects forged constant declaration or write')
    end do
    print '(a)', 'PASS: derived named constant baseline, 21 adapter and 18 runtime mutations'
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
