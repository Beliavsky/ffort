! SPDX-License-Identifier: MIT
program test_component_arrays_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type t'//nl// &
        'real(8),allocatable::x(:,:)'//nl//'integer,allocatable::y(:)'//nl//'end type'//nl//'end module'//nl// &
        'program main'//nl//'use m'//nl//'type(t)::a'//nl//'real(8)::observed'//nl// &
        'allocate(a%x(-1:2,3))'//nl//'a%x(0,1)=42.0_8'//nl//'observed=a%x(0,1)'//nl// &
        'deallocate(a%x)'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,k,a,w,e
    do j=0,8
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'array component fixture did not parse'
        end if
        a=0;w=0;e=0
        do k=1,p%nc
            if(p%code(k)%op==op_allocate)a=k
            if(p%code(k)%op==op_assign.and.p%code(k)%component>0)w=k
        end do
        do k=1,p%ne
            if(p%expressions(k)%kind==ex_component_element)e=k
        end do
        if(min(a,w,e)<1)error stop 'array component fixture metadata missing'
        select case(j)
        case(1)
            p%derived_types(1)%component_ranks(1)=1
        case(2)
            p%derived_types(1)%component_allocatable(1)=.false.
        case(3)
            p%code(a)%component=2
        case(4)
            p%code(a)%items(1)=0
        case(5)
            p%code(w)%third=0
        case(6)
            p%expressions(e)%third=0
        case(7)
            p%expressions(e)%rank=1
        case(8)
            p%expressions(p%expressions(e)%left)%symbol=2
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(j==0))then
            print *, 'Unexpected array component frontend result',j,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 9 array component frontend metadata checks'
end program
