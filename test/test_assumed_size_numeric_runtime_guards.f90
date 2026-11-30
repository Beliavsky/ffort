! SPDX-License-Identifier: MIT
program test_assumed_size_numeric_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine first(items,delta)'//nl//'integer,intent(inout)::items(*)'//nl// &
        'integer,intent(in)::delta'//nl//'items(1)=items(1)+delta'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'integer,allocatable::samples(:)'//nl//'allocate(samples(-2:0))'//nl//'samples(-2)=15'//nl// &
        'samples(-1)=11'//nl//'call first(samples,2)'//nl// &
        'if(samples(-2)/=17.or.samples(-1)/=11.or.lbound(samples,1)/=-2) error stop 8'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,call_pc,write_pc,dummy,actual,s,read_expr,trial
    trial=0;call_pc=0;write_pc=0;read_expr=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parses')
    do j=1,p%nc
        if(p%code(j)%op==op_call)call_pc=j
        if(p%code(j)%op==op_assign.and.p%code(j)%scope==1)write_pc=j
    end do
    call expect(min(call_pc,write_pc)>0,'call and assumed-size element store')
    dummy=p%procedures(p%code(call_pc)%symbol)%args(1)
    actual=p%code(call_pc)%items(1);s=p%expressions(actual)%symbol
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_element.and.p%expressions(j)%symbol==dummy)read_expr=j
    end do
    call expect(read_expr>0,'assumed-size element read')
    call execute_program(p,d)
    call expect(d%code==0,'byte-preserving copyback and nonunit caller bounds')
    do trial=1,9
        bad=p
        select case(trial)
        case(1)
            bad%symbols(dummy)%assumed_shape=.true.
        case(2)
            bad%symbols(dummy)%is_optional=.true.
        case(3)
            bad%symbols(dummy)%upper_bound=6
        case(4)
            bad%symbols(s)%is_target=.true.
        case(5)
            bad%expressions(actual)%parenthesized=.true.
        case(6)
            bad%code(call_pc)%items(2)=actual
        case(7)
            bad%expressions(read_expr)%kind=ex_variable
        case(8)
            bad%code(write_pc)%b=0
        case(9)
            bad%expressions(read_expr)%rank=1
        end select
        if(trial<7)then
            call expect(.not.valid_assumed_size_numeric_call(bad,bad%code(call_pc)%symbol,bad%code(call_pc)%items,0), &
                        'changed shape/actual/alias proof fails')
        else
            call expect(.not.valid_assumed_size_numeric_uses(bad),'forged whole-array use fails')
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects forged descriptor or use')
    end do
    print '(a)','PASS: nine malformed assumed-size numeric associations and uses rejected'
contains
    subroutine expect(ok,why)
        logical,intent(in)::ok
        character(*),intent(in)::why
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',why
        if(allocated(d%message))write(*,'(a)')d%message
        error stop 1
    end subroutine
end program
