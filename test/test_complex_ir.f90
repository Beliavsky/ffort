! SPDX-License-Identifier: MIT
program test_complex_ir
    use, intrinsic :: iso_fortran_env, only: real64, int64
    use fi_ir
    implicit none
    type(program_t) :: p
    type(expr_t) :: original
    integer :: checks, mutation
    checks=0
    allocate(p%expressions(7),p%symbols(1))
    p%ne=7;p%ns=0
    p%expressions(1)=expr_t(kind=ex_literal,typ=ty_integer)
    p%expressions(1)%value=value_t(tag=ty_integer,i=1_int64)
    p%expressions(2)=expr_t(kind=ex_literal,typ=ty_real,real_kind=8)
    p%expressions(2)%value=value_t(tag=ty_real,real_kind=8,r=2.0_real64)
    p%expressions(3)=expr_t(kind=ex_literal,typ=ty_complex,real_kind=8,left=1,right=2)
    p%expressions(3)%value=value_t(tag=ty_complex,real_kind=8,c=(1.0_real64,2.0_real64))
    p%expressions(4)=expr_t(kind=ex_literal,typ=ty_integer)
    p%expressions(4)%value=value_t(tag=ty_integer,i=1_int64)
    p%expressions(5)=expr_t(kind=ex_constructor,typ=ty_integer,rank=1,extent=1_int64)
    p%expressions(5)%args=[4]
    p%expressions(6)=expr_t(kind=ex_constructor,typ=ty_complex,real_kind=8,rank=1,extent=1_int64)
    p%expressions(6)%args=[3]
    p%expressions(7)=expr_t(kind=ex_call,op='reshape',typ=ty_complex,real_kind=8,rank=1,extent=-1_int64,intrinsic_mask=3)
    p%expressions(7)%args=[6,5]
    call expect(valid_reshape_header(p,7),'complex RESHAPE source')
    call expect(valid_constructor_rank_items(p,6),'complex constructor rank items')
    call expect(valid_constructor_tree(p,6),'complex constructor tree')
    original=p%expressions(3)
    do mutation=1,7
        p%expressions(3)=original
        select case(mutation)
        case(1);p%expressions(3)%value%i=1
        case(2);p%expressions(3)%value%r=1
        case(3);p%expressions(3)%value%l=.true.
        case(4);p%expressions(3)%value%s='forged'
        case(5);p%expressions(3)%value%tag=ty_real
        case(6);p%expressions(3)%real_kind=16
        case(7);p%expressions(3)%left=3
        end select
        call expect(.not.valid_reshape_header(p,7),'complex literal forged payload/cycle')
    end do
    p%expressions(3)=original
    p%expressions(1)%value%c=(1.0_real64,0.0_real64)
    call expect(.not.valid_reshape_header(p,7),'integer literal complex payload')
    p%expressions(1)%value%c=(0.0_real64,0.0_real64)
    p%expressions(2)%value%c=(0.0_real64,1.0_real64)
    call expect(.not.valid_reshape_header(p,7),'real literal complex payload')
    p%expressions(2)%value%c=(0.0_real64,0.0_real64)
    p%expressions(7)%value%c=(1.0_real64,1.0_real64)
    call expect(.not.valid_reshape_header(p,7),'nonliteral complex cache')
    p%expressions(7)%value%c=(0.0_real64,0.0_real64)
    call expect(valid_reshape_header(p,7),'restored complex RESHAPE')
    p%ns=1;p%ne=2
    p%symbols(1)=symbol_t(typ=ty_complex,real_kind=8,rank=2,upper_bound=2_int64,upper_bound2=2_int64)
    p%expressions(1)=expr_t(kind=ex_variable,typ=ty_complex,real_kind=8,rank=2,extent=4_int64,dims=[2_int64,2_int64,1_int64],symbol=1)
    p%expressions(2)=expr_t(kind=ex_call,op='transpose',typ=ty_complex,real_kind=8,rank=2,extent=-1_int64,dims=-1_int64)
    p%expressions(2)%args=[1]
    call expect(valid_matrix_intrinsic(p,2),'complex TRANSPOSE')
    p%expressions(2)%real_kind=4
    call expect(.not.valid_matrix_intrinsic(p,2),'TRANSPOSE changed kind')
    p%expressions(2)%real_kind=8
    p%expressions(2)%op='norm2';p%expressions(2)%rank=0;p%expressions(2)%extent=0;p%expressions(2)%dims=0
    call expect(.not.valid_matrix_intrinsic(p,2),'NORM2 remains real only')
    print '(a,i0,a)','PASS ',checks,' complex IR checks'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,label
            error stop 1
        end if
    end subroutine
end program test_complex_ir
