! SPDX-License-Identifier: MIT
program test_pointer_value_actual_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'contains'//nl// &
        'subroutine modify(a,b)'//nl//'real,intent(out)::a(:),b(:)'//nl// &
        'a=7.0'//nl//'b=9.0'//nl//'end subroutine'//nl// &
        'real function totals(a,b)'//nl//'real,intent(in)::a(:),b(:)'//nl// &
        'totals=sum(a)+sum(b)'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:modify,totals'//nl//'implicit none'//nl// &
        'real,target::v(4)'//nl//'real,pointer::a(:),b(:)'//nl// &
        'v=1.0'//nl//'a=>v(:2)'//nl//'b=>v(3:)'//nl// &
        'call modify(a(:2), & ! first pointer slice'//nl//'  b(:2))'//nl// &
        'print *,totals(a,b)'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,i,callee,first,second,func,first_bound,second_bound,root_a,root_b
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser admits whole input and writable continued slices')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently verifies both sets of slots')
    callee=0;func=0
    do i=1,p%nc
        if(p%code(i)%op==op_call)callee=i
    end do
    do i=1,p%ne
        if(p%expressions(i)%kind==ex_user_call)func=i
    end do
    call expect(min(callee,func)>0,'CALL and function IR available')
    first=p%code(callee)%items(1);second=p%code(callee)%items(2)
    first_bound=p%expressions(first)%right;second_bound=p%expressions(second)%right
    root_a=p%expressions(func)%args(1);root_b=p%expressions(func)%args(2)
    call expect(min(first,second,first_bound,second_bound,root_a,root_b)>0,'whole roots and equal-valued separate bound sites')
    do trial=1,6
        bad=p
        select case(trial)
        case(1)
            bad%code(callee)%items=[second,first]
        case(2)
            bad%expressions(first)%right=second_bound
        case(3)
            bad%expressions(first)%column=bad%expressions(first)%column+1
        case(4)
            bad%expressions(func)%args=[root_b,root_a]
        case(5)
            bad%expressions(root_a)%column=bad%expressions(root_a)%column+1
        case(6)
            bad%expressions(second)%parenthesized=.true.
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'forged actual slot, occurrence or grouping rejected')
    end do
    print '(a)','PASS: six pointer actual source guard mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
