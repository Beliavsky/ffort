! SPDX-License-Identifier: MIT
program test_implied_shape_parameter_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program demo'//nl//'implicit none'//nl// &
        'integer,parameter :: a(-1:*)=[4,5,6]'//nl//'integer,parameter :: b(*)=[integer::]'//nl// &
        'if (lbound(a,1)/=-1.or.ubound(a,1)/=1.or.a(0)/=5.or.size(b)/=0) error stop 1'//nl//'end program'
    type(program_t)::base,bad
    type(diagnostic_t)::d
    integer::a,b,e,first,trial,j,lower_root
    trial=0;a=0;b=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'parse source')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'verify source')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'execute source')
    do j=1,base%ns
        if(base%symbols(j)%name=='a')a=j
        if(base%symbols(j)%name=='b')b=j
    end do
    call expect(min(a,b)>0,'both named constants exist')
    e=base%symbols(a)%initializer_expr;first=base%expressions(e)%args(1)
    lower_root=base%symbols(a)%lower_expr
    call expect(valid_implied_shape_parameter(base,a).and.valid_implied_shape_parameter(base,b), &
                'both fixed array PARAMETER descriptors canonical')
    do trial=1,24
        bad=base
        select case(trial)
        case(1); bad%symbols(a)%column=bad%symbols(a)%column+1
        case(2); bad%expressions(lower_root)%line=bad%expressions(lower_root)%line+1
        case(3); bad%expressions(first)%value%i=3_int64
        case(4); bad%symbols(a)%constant_values(1)%i=3_int64
        case(5); bad%symbols(a)%is_implied_shape_parameter=.false.
        case(6); bad%symbols(a)%lower_bound= -2_int64
        case(7); bad%symbols(a)%upper_bound=2_int64
        case(8); bad%symbols(a)%upper_expr=first
        case(9); bad%expressions(e)%extent=4_int64
        case(10); bad%expressions(e)%rank=2
        case(11); bad%expressions(e)%args(1)=e
        case(12); bad%expressions(e)%args(1)=0
        case(13); bad%symbols(a)%initializer_expr=base%ne+1
        case(14); bad%symbols(a)%parameter_ready=.false.
        case(15); bad%symbols(a)%is_parameter=.false.
        case(16); bad%symbols(a)%is_dummy=.true.
        case(17); bad%symbols(a)%assumed_shape=.true.
        case(18); bad%symbols(a)%is_allocatable=.true.
        case(19); bad%symbols(a)%is_pointer=.true.
        case(20); bad%symbols(a)%constant_values(2)%real_kind=8
        case(21); deallocate(bad%symbols(a)%constant_values)
        case(22); bad%symbols(b)%upper_bound=1_int64
        case(23); bad%expressions(base%symbols(b)%initializer_expr)%op='real'
        case(24); bad%symbols(a)%lower_expr=first
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged implied shape')
        if(trial<=5)cycle ! Source-only identity and exact scalar cache comparison use the independent adapter.
        call expect(.not.valid_implied_shape_parameter(bad,merge(b,a,trial==22.or.trial==23)), &
                    'shared descriptor proof rejects mutation')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed implied-shape metadata')
    end do
    print '(a)', 'PASS: implied-shape PARAMETER, 24 adapter and 19 runtime mutations'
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
