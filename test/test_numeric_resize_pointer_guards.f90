! SPDX-License-Identifier: MIT
program test_numeric_resize_pointer_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'module resizing'//nl//'implicit none'//nl//'contains'//nl//'function grow(old,n) result(new)'//nl// &
        'real, pointer :: old(:),new(:)'//nl//'integer, intent(in) :: n'//nl//'integer :: k'//nl// &
        'allocate(new(n))'//nl//'if(.not.associated(old)) return'//nl//'k=min(size(old),n)'//nl// &
        'new(1:k)=old(1:k)'//nl//'deallocate(old)'//nl//'end function'//nl//'end module'//nl// &
        'program demo'//nl//'use resizing, only: grow'//nl//'implicit none'//nl//'real, pointer :: p(:)'//nl// &
        'allocate(p(2))'//nl//'p=[3.0,4.0]'//nl//'p=>grow(p,3)'//nl// &
        'if(sum(p(1:2))/=7.0) error stop 1'//nl//'deallocate(p)'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: trial,j,copy,assign,arg

    trial=0
    call parse_subset(src,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(src,good,diag)
    call expect(diag%code==0,'adapter')
    call execute_program(good,diag,max_steps=10000_int64)
    call expect(diag%code==0,'execute')
    copy=0;assign=0
    do j=1,good%nc
        if(valid_numeric_resize_copy(good,good%code(j)))copy=j
        if(valid_numeric_pointer_result_assignment(good,good%code(j)))assign=j
    end do
    call expect(copy>0.and.assign>0,'instruction proof')
    arg=good%expressions(good%code(assign)%a)%args(1)
    do trial=1,4
        bad=good
        select case(trial)
        case(1); bad%code(copy)%a=bad%code(copy)%c
        case(2); bad%code(copy)%component=1
        case(3); bad%expressions(arg)%parenthesized=.true.
        case(4); bad%expressions(arg)%rank=0
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'must reject forged pointer resize')
    end do
    print '(a)','PASS: four forged pointer resize contexts rejected'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
