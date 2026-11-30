! SPDX-License-Identifier: MIT
program test_optional_character_spec_length
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine width(ivec,twin,values)'//nl//'character(*),intent(in) :: ivec(:),twin(:)'//nl// &
        'character(len=len(ivec)),intent(out),optional,allocatable :: values(:)'//nl// &
        'if(.not.present(values)) return'//nl//'allocate(values(-1:0))'//nl// &
        "values(-1)=ivec(1)"//nl//"values(0)=ivec(2)"//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'character(3) :: v(2)'//nl// &
        'character(3),allocatable :: got(:)'//nl//'character(2),allocatable :: narrow(:)'//nl// &
        'allocate(got(5:6),narrow(7:8))'//nl//"v(1)='abc'"//nl//"v(2)='xyz'"//nl// &
        'call width(v,v)'//nl//'call width(v,v,got)'//nl// &
        "if(len(got)/=3.or.lbound(got,1)/=-1.or.got(-1)/='abc'.or.got(0)/='xyz') error stop 1"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,proc,input,sibling,output,expr,arg,actual,wrong,call_pc
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'producer lowers LEN of required assumed-length input')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'adapter verifies exact length and optional source')
    call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'omitted and present optional output')
    proc=0;wrong=0;call_pc=0
    do k=1,p%np
        if(p%procedures(k)%name=='width')proc=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='narrow')wrong=k
    end do
    call expect(min(proc,wrong)>0,'locate source procedure and width-mismatched actual')
    do k=1,p%nc
        if(p%code(k)%op==op_call.and.p%code(k)%symbol==proc)call_pc=k
    end do
    call expect(call_pc>0,'present call')
    input=p%procedures(proc)%args(1)
    sibling=p%procedures(proc)%args(2)
    output=p%procedures(proc)%args(3)
    actual=p%code(call_pc)%items(3)
    expr=p%symbols(output)%length_expr;arg=p%expressions(expr)%args(1)
    call expect(valid_character_length_dummy(p,output),'shared current LEN proof')

    do trial=1,12
        bad=p
        select case(trial)
        case(1); bad%symbols(input)%is_optional=.true.
        case(2); bad%symbols(input)%dummy_intent=3
        case(3); bad%symbols(input)%is_target=.true.
        case(4); bad%symbols(output)%is_target=.true.
        case(5); bad%symbols(output)%rank=2
        case(6); bad%expressions(arg)%rank=0
        case(7); bad%expressions(arg)%scope=0
        case(8); bad%expressions(expr)%op='len_trim'
        case(9); bad%expressions(expr)%args(1)=expr
        case(10); bad%expressions(arg)%symbol=sibling ! Another valid descriptor, denied by exact source proof.
        case(11)
            bad%expressions(actual)%symbol=wrong
            bad%expressions(actual)%character_len=2
        case(12); bad%symbols(output)%character_len=3 ! Cache must not erase runtime dependence.
        end select
        if(trial<=9)call expect(.not.valid_character_length_dummy(bad,output),'canonical LEN declaration guard')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject wrong declaration or exact occurrence')
        if(trial==10)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed optional width metadata')
        if(trial==11)then
            call expect(allocated(d%message),'mismatched width diagnostic')
            call expect(index(d%message,'length differs from specification-length dummy')>0, &
                'specific width mismatch, before execution')
        end if
    end do
    print '(a)','PASS: fixed OPTIONAL CHARACTER output, 12 adapter and 11 runtime guards'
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
