! SPDX-License-Identifier: MIT
program test_local_record_element_copy
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type :: rec'//nl//'integer :: stamp=3, extra'//nl//'end type'//nl// &
        'type :: clone'//nl//'integer :: stamp=3, extra'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'type(rec),allocatable :: rows(:)'//nl// &
        'type(rec) :: src'//nl//'type(rec) :: duplicate'//nl//'integer :: j'//nl// &
        'allocate(rows(-2:0))'//nl//'j=-1'//nl//'src%extra=27'//nl//'duplicate%extra=27'//nl// &
        'rows(j)=src'//nl//'src%extra=44'//nl//'if(rows(-1)%stamp/=3.or.rows(-1)%extra/=27) error stop 1'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,pc,rows,rhs,idx,src,duplicate,other
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parses')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source verifies')
    call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'whole record element copy is independent of later scalar changes')
    pc=0;duplicate=0;other=0
    do k=1,p%nc
        if(p%code(k)%op==op_assign.and.p%code(k)%line==21)pc=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='duplicate')duplicate=k
    end do
    do k=1,p%nt
        if(p%derived_types(k)%name=='clone')other=ty_derived_base+k
    end do
    call expect(min(pc,duplicate,other)>0,'locate copy statement and distinct bindings')
    rows=p%code(pc)%symbol;rhs=p%code(pc)%a;idx=p%code(pc)%b
    call expect(min(rows,rhs,idx)>0,'closed whole-record element instruction')
    src=p%expressions(rhs)%symbol
    call expect(src>0.and.p%expressions(rhs)%kind==ex_variable,'bare scalar source')
    do trial=1,17
        bad=p
        select case(trial)
        case(1); bad%symbols(rows)%is_target=.true.
        case(2); bad%symbols(rows)%is_pointer=.true.
        case(3); bad%symbols(rows)%rank=2
        case(4); bad%symbols(src)%is_target=.true.
        case(5); bad%symbols(src)%is_saved=.true.
        case(6); bad%symbols(src)%is_dummy=.true.
        case(7); bad%symbols(src)%rank=1
        case(8)
            bad%symbols(src)%typ=other
            bad%expressions(rhs)%typ=other
        case(9); bad%expressions(rhs)%parenthesized=.true.
        case(10); bad%expressions(rhs)%scope=1
        case(11); bad%expressions(idx)%rank=1
        case(12); bad%expressions(idx)%typ=ty_real
        case(13); bad%code(pc)%b=0
        case(14); bad%code(pc)%a=p%ne+1
        case(15); bad%code(pc)%third=idx
        case(16); bad%expressions(rhs)%symbol=duplicate ! Same type and value; wrong source binding.
        case(17); bad%expressions(idx)%column=bad%expressions(idx)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed whole-element copy or wrong occurrence')
        if(trial>=16)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed whole-element copy')
    end do
    print '(a)','PASS: private whole-record element copy, 17 adapter and 15 runtime mutations'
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
