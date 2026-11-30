! SPDX-License-Identifier: MIT
program test_matrix_resize_pointer_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'module pool'//nl//'implicit none'//nl//'contains'//nl//'function grow(old,n,m) result(new)'//nl// &
        'integer, pointer :: old(:,:),new(:,:)'//nl//'integer, intent(in) :: n,m'//nl//'integer :: k,l'//nl// &
        'allocate(new(n,m))'//nl//'if(.not.associated(old)) return'//nl//'k=min(size(old,1),n)'//nl//'l=min(size(old,2),m)'//nl// &
        'new(1:k,1:l)=old(1:k,1:l)'//nl//'deallocate(old)'//nl//'end function'//nl//'end module'//nl// &
        'program demo'//nl//'use pool, only: grow'//nl//'implicit none'//nl//'integer, pointer :: p(:,:)'//nl// &
        'allocate(p(1,2))'//nl//'p(1,1)=5'//nl//'p(1,2)=6'//nl//'p=>grow(p,2,1)'//nl// &
        'if(p(1,1)/=5.or.size(p,2)/=1) error stop 1'//nl//'deallocate(p)'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: trial,j,copy,assign,arg,dummy,dest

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
    dummy=good%expressions(good%code(copy)%a)%symbol
    do trial=1,6
        bad=good
        select case(trial)
        case(1); bad%expressions(arg)%dims(2)=2_int64
        case(2); bad%expressions(bad%code(assign)%a)%rank=1
        case(3); bad%expressions(bad%code(copy)%a)%triplet(2)=.false.
        case(4); bad%expressions(bad%code(copy)%c)%right2=0
        case(5); bad%symbols(dummy)%upper_bound2=1
        case(6); bad%symbols(dest)%lower_bound2=2
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'must reject forged rank-two pointer metadata')
    end do
    print '(a)','PASS: six forged rank-two POINTER resize contexts rejected'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program test_matrix_resize_pointer_guards
