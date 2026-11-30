! SPDX-License-Identifier: MIT
program test_character_resize_pointer_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'module pool'//nl//'implicit none'//nl//'contains'//nl//'function grow(old,n) result(new)'//nl// &
        'character(1), pointer :: old(:),new(:)'//nl//'integer, intent(in) :: n'//nl//'integer :: k'//nl// &
        'allocate(new(n))'//nl//'if(.not.associated(old)) return'//nl//'k=min(size(old),n)'//nl// &
        'new(1:k)=old(1:k)'//nl//'deallocate(old)'//nl//'end function'//nl//'end module'//nl// &
        'program demo'//nl//'use pool, only: grow'//nl//'implicit none'//nl//'character(1), pointer :: p(:)'//nl// &
        'allocate(p(1))'//nl//"p(1)='a'"//nl//'p=>grow(p,2)'//nl// &
        "if(p(1)/='a') error stop 1"//nl//'deallocate(p)'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: trial,j,copy,assign,arg,dummy,dest,length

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
    dest=good%code(assign)%symbol
    length=good%symbols(dest)%length_expr
    dummy=good%expressions(good%code(copy)%a)%symbol
    do trial=1,6
        bad=good
        select case(trial)
        case(1); bad%expressions(arg)%character_len=2
        case(2); bad%expressions(bad%code(assign)%a)%character_len=-1
        case(3); bad%expressions(bad%code(copy)%a)%character_len=-1
        case(4); bad%symbols(dummy)%real_kind=8
        case(5); bad%expressions(length)%value%i=0
        case(6); bad%symbols(dest)%deferred_character=.true.
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'must reject forged CHARACTER pointer metadata')
    end do
    print '(a)','PASS: six forged CHARACTER(1) POINTER resize contexts rejected'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program test_character_resize_pointer_guards
