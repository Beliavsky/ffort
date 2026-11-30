program test_complex_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(*), parameter :: nl = new_line('a')
    character(:), allocatable :: source
    integer :: mutation, j, lit, call_index, binary, checks, pc, part_read, part_write, base
    checks=0
    source='program p'//nl//'implicit none'//nl// &
        'complex(kind=8) :: z'//nl//'complex :: w'//nl// &
        'z = cmplx(1.0,2.0,kind=8)'//nl//'w = (3.0,0.0)'//nl// &
        'z = z + w'//nl//'print *, abs(z), aimag(z), conjg(z)'//nl//'end program'
    do mutation=0,11
        call parse_subset(source,p,d)
        call expect(d%code==0,'baseline subset parse')
        lit=0;call_index=0;binary=0
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_literal.and.p%expressions(j)%typ==ty_complex)lit=j
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='cmplx')call_index=j
            if(p%expressions(j)%kind==ex_binary.and.p%expressions(j)%op=='+')binary=j
        end do
        call expect(lit>0.and.call_index>0.and.binary>0,'target expressions present')
        select case(mutation)
        case(1);p%expressions(lit)%value%c=(3.0_real64,5.0_real64)
        case(2);p%expressions(lit)%real_kind=8
        case(3);p%expressions(lit)%left=p%expressions(lit)%right
        case(4);p%expressions(lit)%line=p%expressions(lit)%line+1
        case(5);p%expressions(lit)%value%r=1.0_real64
        case(6);p%expressions(call_index)%intrinsic_mask=3
        case(7);p%expressions(call_index)%real_kind=4
        case(8);p%expressions(binary)%typ=ty_real
        case(9);p%expressions(binary)%value%c=(1.0_real64,0.0_real64)
        case(10);p%expressions(lit)%rank=1
        case(11);p%expressions(lit)%value%c=cmplx(3.0_real64,-0.0_real64,real64)
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(mutation==0),'strict COMPLEX source and metadata')
    end do
    source='program p'//nl//'implicit none'//nl// &
        'complex(kind=8) :: z(2,2)'//nl//'real :: r(2,2)'//nl// &
        'z = cmplx(1.0,2.0,kind=8)'//nl//'r = 2.0'//nl// &
        'print *, matmul(r,z), dot_product(r(:,1),z(:,1))'//nl//'end program'
    do mutation=0,5
        call parse_subset(source,p,d)
        call expect(d%code==0,'matrix baseline subset parse')
        lit=0;call_index=0
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='matmul')call_index=j
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='dot_product')lit=j
        end do
        call expect(lit>0.and.call_index>0,'matrix target expressions present')
        select case(mutation)
        case(1);p%expressions(call_index)%real_kind=4
        case(2);p%expressions(call_index)%typ=ty_real
        case(3);p%expressions(call_index)%rank=1
        case(4);p%expressions(call_index)%args(1)=p%expressions(call_index)%args(2)
        case(5);p%expressions(lit)%real_kind=4
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(mutation==0),'strict COMPLEX matrix metadata')
    end do
    source='program p'//nl//'implicit none'//nl// &
        'integer(kind=8), parameter :: k=1_8'//nl//'complex :: z'//nl// &
        'z=(k,2)'//nl//'print *, z'//nl//'end program'
    call parse_subset(source,p,d)
    call expect(d%code==0,'INTEGER(8) literal component parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'INTEGER(8) component does not widen COMPLEX kind')
    source='program p'//nl//'implicit none'//nl// &
        'complex(kind=8) :: z(2), w(2)'//nl// &
        'z%re=1.0'//nl//'z(1)%im=2.0'//nl// &
        'print *, z%re, w%im'//nl//'end program'
    do mutation=0,10
        call parse_subset(source,p,d)
        call expect(d%code==0,'complex component baseline subset parse')
        pc=0;part_read=0;part_write=0
        do j=1,p%nc
            if(p%code(j)%op/=op_assign.or.p%code(j)%c<=0) cycle
            lit=p%code(j)%c
            if(p%expressions(lit)%kind/=ex_complex_part.or.p%expressions(lit)%rank/=1) cycle
            pc=j;part_write=lit
        end do
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_complex_part.and.p%expressions(j)%symbol==2.and. &
               p%expressions(j)%rank==1) part_read=j
        end do
        call expect(pc>0.and.part_read>0.and.part_write>0,'complex component roots present')
        base=p%expressions(part_read)%left
        select case(mutation)
        case(1);p%expressions(part_read)%symbol=1
        case(2);p%expressions(part_read)%real_kind=4
        case(3);p%expressions(part_read)%typ=ty_complex
        case(4);p%expressions(part_read)%rank=0
        case(5);p%expressions(part_read)%dims(1)=3
        case(6);p%expressions(part_read)%left=p%expressions(part_write)%left
        case(7);p%expressions(base)%parenthesized=.true.
        case(8);p%code(pc)%c=part_read
        case(9);p%code(pc)%b=p%code(pc)%a
        case(10);p%expressions(part_write)%symbol=2
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(mutation==0),'strict COMPLEX component metadata')
    end do
    print '(a,i0,a)', 'PASS ',checks,' COMPLEX frontend checks'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,label,mutation,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end subroutine
end program
