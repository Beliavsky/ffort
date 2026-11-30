! SPDX-License-Identifier: MIT
program test_local_backward_goto_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a'),src= &
        'program p'//nl//'implicit none'//nl//'integer::n,k'//nl//'n=0'//nl//'k=0'//nl// &
        'if (n==0) then'//nl//'  10 n=n+1'//nl//'  if (n<3) goto 10'//nl// &
        'else'//nl//'  20 k=k+1'//nl//'  if (k<3) goto 20'//nl//'end if'//nl//'end program'
    type(program_t) :: original, bad
    type(diagnostic_t) :: diag
    integer :: pc,j,checks,mutation,go_then,go_else,label_then,label_else,target_symbol
    checks=0; mutation=0; go_then=0;go_else=0;label_then=0;label_else=0
    call parse_subset(src,original,diag)
    call require(diag%code==0,'parse')
    call require(valid_goto_metadata(original),'shared proof')
    call verify_frontend(src,original,diag)
    call require(diag%code==0,'producer verification')
    call execute_program(original,diag)
    call require(diag%code==0,'execution')
    do j=1,original%nc
        if(original%code(j)%statement_label==10) label_then=j
        if(original%code(j)%statement_label==20) label_else=j
        if(original%code(j)%op/=op_goto)cycle
        if(original%code(j)%a==10)go_then=j
        if(original%code(j)%a==20)go_else=j
    end do
    call require(min(go_then,go_else,label_then,label_else)>0,'instruction identities')
    target_symbol=original%code(label_then)%symbol
    do mutation=1,13
        bad=original
        select case(mutation)
        case(1)
            ! Keep the original THEN edge and retarget ELSE to the earlier THEN.
            bad%code(go_else)%a=10
            bad%code(go_else)%target=label_then
        case(2)
            bad%code(go_then)%a=20
            bad%code(go_then)%target=label_else
        case(3)
            bad%code(label_then)%lexical_block=1
        case(4)
            bad%code(label_then)%op=op_continue
        case(5)
            bad%code(label_then)%b=bad%code(label_then)%a
        case(6)
            bad%code(label_then)%err_expr=bad%code(label_then)%a
        case(7)
            bad%symbols(target_symbol)%is_dummy=.true.
        case(8)
            bad%symbols(target_symbol)%is_saved=.true.
        case(9)
            bad%symbols(target_symbol)%is_target=.true.
        case(10)
            bad%expressions(bad%code(label_then)%a)%rank=1
        case(11)
            bad%code(go_then)%target=0
        case(12)
            bad%code(go_then)%a=0
        case(13)
            ! A canonical API-level relabel is not the same source.
            bad%code(label_then)%statement_label=30
            bad%code(go_then)%a=30
            call require(valid_goto_metadata(bad),'alternate valid IR label')
            diag=diagnostic_t()
            call verify_frontend(src,bad,diag)
            call require(diag%code/=0,'producer rejects IR-only renaming')
            cycle
        end select
        call require(.not.valid_goto_metadata(bad),'shared proof rejects mutation')
        diag=diagnostic_t()
        call verify_frontend(src,bad,diag)
        call require(diag%code/=0,'frontend rejects mutation')
        diag=diagnostic_t()
        call execute_program(bad,diag)
        call require(diag%code/=0,'runtime rejects mutation')
    end do
    print '(a,i0)','PASS: local backward GO TO IR checks: ',checks
contains
    subroutine require(ok,where)
        logical,intent(in)::ok
        character(*),intent(in)::where
        checks=checks+1
        if(ok)return
        write(*,*)where,' mutation=',mutation
        if(allocated(diag%message))write(*,*)diag%message
        error stop 1
    end subroutine
end program
