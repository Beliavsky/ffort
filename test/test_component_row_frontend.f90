! SPDX-License-Identifier: MIT
program test_component_row_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type t'//nl// &
        'integer,allocatable::x(:,:)'//nl//'integer,allocatable::y(:,:)'//nl// &
        'end type'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
        'type(t)::a'//nl//'integer :: i, j'//nl//'i=1'//nl//'j=2'//nl// &
        'allocate(a%x(2,3))'//nl//'a%x=42'//nl//'write(*,*) a%x(i,:)'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::m,k,e,root,j
    do m=0,7
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'component row fixture did not parse'
        end if
        e=0;j=0
        do k=1,p%ne
            if(p%expressions(k)%kind==ex_component_row)e=k
        end do
        do k=1,p%nc
            if(p%code(k)%op==op_assign.and.p%code(k)%component==0)j=p%code(k)%a
        end do
        if(min(e,j)<1)error stop 'component row fixture metadata missing'
        root=p%expressions(e)%left
        select case(m)
        case(1)
            p%expressions(root)%symbol=2
        case(2)
            p%expressions(e)%rank=2
        case(3)
            p%expressions(e)%column=p%expressions(e)%column+1
        case(4)
            p%expressions(e)%third=p%expressions(e)%right
        case(5)
            p%expressions(e)%right=j
        case(6)
            p%expressions(e)%extent=3
        case(7)
            p%expressions(e)%triplet(2)=.not.p%expressions(e)%triplet(2)
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(m==0))then
            print *, 'Unexpected component row frontend result',m,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 8 component row frontend checks'
end program
