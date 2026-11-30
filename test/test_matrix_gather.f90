! SPDX-License-Identifier: MIT
program test_matrix_gather
    use,intrinsic::iso_fortran_env,only:int64
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source='program p'//nl//'implicit none'//nl// &
        'integer::a(-1:1,4:5),b(3,3),r(3),c(3)'//nl// &
        'a=reshape([1,2,3,4,5,6],[3,2])'//nl//'r=[1,-1,1]'//nl//'c=[5,4,5]'//nl// &
        'b=a(r,c)'//nl//'if(any(b/=reshape([6,4,6,3,1,3,6,4,6],[3,3]))) error stop 1'//nl//'end program'
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::i,j,g,child,checks=0
    call parse_subset(source,p,d);call check(d%code==0,'parse')
    call verify_frontend(source,p,d);call check(d%code==0,'frontend')
    call execute_program(p,d);call check(d%code==0,'Cartesian order and duplicate values')
    g=0
    do i=1,p%ne
        if(p%expressions(i)%kind==ex_gather_rows)g=i
    end do
    call check(g>0,'gather exists');child=p%expressions(g)%left2
    do j=1,28
        q=p
        associate(e=>q%expressions(g))
        select case(j)
        case(1);e%symbol=0
        case(2);e%rank=1
        case(3);e%extent=0
        case(4);e%dims=[3_int64,3_int64,1_int64]
        case(5);e%typ=ty_logical
        case(6);e%real_kind=16
        case(7);e%left=0
        case(8);e%left2=0
        case(9);e%right=1
        case(10);e%stride=1
        case(11);e%right2=1
        case(12);e%stride2=1
        case(13);e%left3=1
        case(14);e%right3=1
        case(15);e%stride3=1
        case(16);e%third=1
        case(17);e%triplet(1)=.true.
        case(18);e%triplet(2)=.true.
        case(19);allocate(e%args(0))
        case(20);e%op='forged'
        case(21);e%left2=p%ne+1
        case(22);e%left2=g
        case(23);q%expressions(child)%typ=ty_real
        case(24);q%expressions(child)%rank=2
        case(25);q%expressions(child)%real_kind=16
        case(26);e%character_len=3
        case(27);e%intrinsic_mask=1
        case(28);e%length_expr=1
        end select
        end associate
        d=diagnostic_t();call execute_program(q,d)
        call check(d%code/=0,'runtime malformed descriptor/second selector')
        d=diagnostic_t();call verify_frontend(source,q,d)
        call check(d%code/=0,'frontend malformed descriptor/second selector')
    end do
    print *,checks,' matrix gather checks passed'
contains
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label,' mutation ',j
            if(allocated(d%message))print *,d%message
            stop 1
        end if
    end subroutine
end program
