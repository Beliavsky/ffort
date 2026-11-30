! SPDX-License-Identifier: MIT
program test_owned_pointer_result_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src= &
        'module factories'//nl//'implicit none'//nl//'contains'//nl//'function fresh(n) result(r)'//nl// &
        'integer, intent(in) :: n'//nl//'real, pointer :: r(:)'//nl//'allocate(r(n))'//nl// &
        'end function'//nl//'end module'//nl//'program demo'//nl//'use factories, only: fresh'//nl// &
        'implicit none'//nl//'real, pointer :: p(:)'//nl//'p=>fresh(2)'//nl//'p=[3.0,4.0]'//nl// &
        'if(sum(p)/=7.0) error stop 1'//nl//'deallocate(p)'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: pc,j,r,s,trial

    trial=0
    call parse_subset(src,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(src,good,diag)
    call expect(diag%code==0,'adapter')
    call execute_program(good,diag,max_steps=10000_int64)
    call expect(diag%code==0,'execute')
    pc=0
    do j=1,good%nc
        if(good%code(j)%op==op_pointer_assign)pc=j
    end do
    call expect(pc>0,'instruction located')
    r=good%code(pc)%a; s=good%code(pc)%symbol
    do trial=1,7
        bad=good
        select case(trial)
        case(1); bad%expressions(r)%rank=0
        case(2); bad%expressions(r)%real_kind=8
        case(3); bad%expressions(r)%args(1)=r
        case(4); bad%code(pc)%component=1
        case(5); bad%expressions(r)%parenthesized=.true.
        case(6); bad%symbols(s)%is_pointer=.false.
        case(7); bad%code(pc)%op=op_assign
        end select
        call expect(.not.valid_numeric_pointer_result_assignment(bad,bad%code(pc)),'IR transfer proof')
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'runtime rejects forged transfer')
    end do
    print '(a)','PASS: seven forged pointer result transfer contexts rejected'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *,trial,label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
