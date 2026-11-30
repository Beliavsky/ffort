! SPDX-License-Identifier: MIT
program test_character_array_substring_ir
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source='program p'//nl// &
        'character(4)::a(2),b(2)'//nl//'integer::lo,hi'//nl// &
        'a=["abcd","efgh"]'//nl//'lo=1'//nl//'hi=3'//nl// &
        'b=a(:)(lo+1:hi)'//nl//'if(any(b/=["bc  ","fg  "]))error stop 1'//nl// &
        'b=a(:)(lo+1:hi)'//nl//'if(any(b/=["bc  ","fg  "]))error stop 2'//nl// &
        'end program'
    type(program_t)::valid,bad
    type(diagnostic_t)::diag
    integer::pc,pc2,j,mutation,root,root2,base,lo,hi,other_lo,other_hi,checks
    checks=0;mutation=0;pc=0;pc2=0
    call parse_subset(source,valid,diag)
    call check(diag%code==0,'parse')
    call verify_frontend(source,valid,diag)
    call check(diag%code==0,'bind')
    call execute_program(valid,diag)
    call check(diag%code==0,'evaluate')
    do j=1,valid%nc
        if(valid%code(j)%op/=op_assign.or.valid%code(j)%a==0)cycle
        if(valid%expressions(valid%code(j)%a)%kind/=ex_character_array_substring)cycle
        if(pc==0)then
            pc=j
        else
            pc2=j
        end if
    end do
    call check(min(pc,pc2)>0,'two exact occurrences')
    root=valid%code(pc)%a;root2=valid%code(pc2)%a
    base=valid%expressions(root)%third
    lo=valid%expressions(root)%left;hi=valid%expressions(root)%right
    other_lo=valid%expressions(root2)%left;other_hi=valid%expressions(root2)%right
    do mutation=1,19
        bad=valid
        select case(mutation)
        case(1);bad%expressions(root)%rank=0
        case(2);bad%expressions(root)%character_len=2
        case(3);bad%expressions(root)%third=root
        case(4);bad%expressions(base)%left=hi
        case(5);bad%expressions(root)%stride=hi
        case(6);bad%expressions(root)%parenthesized=.true.
        case(7);bad%expressions(root)%value%i=1
        case(8);bad%code(pc)%b=hi
        case(9);bad%code(pc)%advance_expr=hi
        case(10);bad%code(pc)%symbol=valid%expressions(hi)%symbol
        case(11);bad%expressions(lo)%kind=ex_user_call
        case(12);bad%symbols(bad%expressions(root)%symbol)%is_target=.true.
        case(13);bad%expressions(root2)%left=lo
        case(14);bad%expressions(root2)%right=hi
        case(15);bad%expressions(other_lo)%left=bad%expressions(lo)%left
        case(16);bad%expressions(other_hi)%line=bad%expressions(hi)%line
        case(17);bad%expressions(root2)%line=bad%expressions(root)%line
        case(18);bad%code(pc2)%a=root
        case(19);bad%expressions(root2)%third=base
        end select
        diag=diagnostic_t()
        call verify_frontend(source,bad,diag)
        call check(diag%code/=0,'forged source or metadata')
        if(mutation<=12)then
            diag=diagnostic_t()
            call execute_program(bad,diag)
            call check(diag%code/=0,'direct execution rejects malformed metadata')
        end if
    end do
    print '(a,i0)','PASS: character array substring IR checks: ',checks
contains
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,mutation
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
