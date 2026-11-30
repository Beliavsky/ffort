! SPDX-License-Identifier: MIT
program test_named_logical_kind_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p, q
    type(diagnostic_t) :: d
    integer :: i, s, k, r, c, a, mutation
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: text = 'module default_kinds'//nl// &
        'integer, parameter :: lgt=kind(.true.)'//nl//'end module'//nl// &
        'program sample'//nl//'use default_kinds, only: lgt'//nl// &
        'logical(lgt) :: flag'//nl//'flag = .true.'//nl//'end program'
    call parse_subset(text,p,d)
    call expect(d%code==0)
    s=0;k=0
    do i=1,p%ns
        if(p%symbols(i)%name=='flag')s=i
        if(p%symbols(i)%name=='lgt')k=i
    end do
    call expect(s>0.and.k>0)
    r=p%symbols(s)%kind_expr;c=p%symbols(k)%initializer_expr
    call expect(min(r,c)>0)
    a=p%expressions(c)%args(1)
    call expect(a>0)
    do mutation=0,9
        q=p
        select case(mutation)
        case(1); q%symbols(k)%constant_value%i=8
        case(2); q%expressions(a)%real_kind=8
        case(3); q%expressions(a)%value%real_kind=8
        case(4); q%expressions(c)%args=[c]
        case(5); q%expressions(c)%op='int'
        case(6); q%expressions(r)%scope=-1
        case(7); q%symbols(k)%is_public=.false.
        case(8); q%symbols(s)%real_kind=8
        case(9); q%expressions(r)%parenthesized=.true.
        end select
        d=diagnostic_t()
        call verify_frontend(text,q,d)
        call expect((d%code==0).eqv.(mutation==0))
        d=diagnostic_t()
        call execute_program(q,d,max_steps=10000_int64)
        call expect((d%code==0).eqv.(mutation==0))
    end do
    print '(a)', 'PASS: named default LOGICAL kind cache, scope, signature and representation guards'
contains
    subroutine expect(ok)
        logical, intent(in) :: ok
        if(ok)return
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
