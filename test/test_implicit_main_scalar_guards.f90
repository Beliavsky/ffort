! SPDX-License-Identifier: MIT
program test_implicit_main_scalar_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter::nl=new_line('a')
    character(*), parameter::source='program demo'//nl//'integer :: checked'//nl// &
        'ipos=4'//nl//'checked=ipos'//nl//'if (checked/=4) error stop 5'//nl// &
        "print '(i0)',ipos"//nl//'end program'
    type(program_t)::base,bad
    type(diagnostic_t)::d
    integer::s,t,i,first,copy,output,root,rhs,trial

    trial=0;s=0;t=0;first=0;copy=0;output=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'parse source')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'verify source')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'execute source')
    do i=1,base%ns
        select case(base%symbols(i)%name)
        case('ipos');s=i
        case('checked');t=i
        end select
    end do
    do i=1,base%nc
        if(base%code(i)%op==op_assign.and.base%code(i)%symbol==s)first=i
        if(base%code(i)%op==op_assign.and.base%code(i)%symbol==t)copy=i
        if(base%code(i)%op==op_print)output=i
    end do
    call expect(min(s,t,first,copy,output)>0,'canonical symbol and uses exist')
    call expect(valid_default_main_scalar_uses(base),'canonical use proof')
    root=base%code(output)%items(1);rhs=base%code(copy)%a

    do trial=1,23
        bad=base
        select case(trial)
        case(1); bad%expressions(root)%column=bad%expressions(root)%column+1
        case(2); bad%code(first)%column=bad%code(first)%column+1;bad%symbols(s)%column=bad%code(first)%column
        case(3); bad%expressions(base%code(first)%a)%value%i=3_int64
        case(4); bad%symbols(s)%is_implicit_main_scalar=.false.
        case(5); bad%code(first)%op=op_continue
        case(6); bad%code(first)%lexical_block=1
        case(7); bad%code(first)%symbol=t
        case(8); bad%code(first)%a=rhs
        case(9); bad%code(first)%column=bad%code(first)%column+1
        case(10); bad%code(first)%b=root
        case(11); bad%code(output)%a=root
        case(12); bad%code(output)%symbol=s
        case(13); bad%code(output)%items=[root,root]
        case(14); bad%expressions(root)%parenthesized=.true.
        case(15); bad%expressions(root)%rank=1
        case(16); bad%expressions(root)%scope=1
        case(17); bad%symbols(s)%is_implicit_main_do=.true.
        case(18); bad%symbols(s)%is_target=.true.
        case(19); bad%symbols(s)%is_dummy=.true.
        case(20); bad%symbols(s)%is_saved=.true.
        case(21); bad%symbols(t)%initializer_expr=root
        case(22); bad%expressions(rhs)%left=root
        case(23); bad%code(output)%advance_expr=root
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed or inconsistent scalar source')
        if(trial<=4)cycle
        call expect(.not.valid_default_main_scalar_uses(bad),'native role proof rejects raw mutation')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed raw scalar metadata')
    end do
    print '(a)', 'PASS: implicit MAIN scalar, 23 adapter and 19 runtime mutations'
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
