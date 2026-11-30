! SPDX-License-Identifier: MIT
program test_component_allocation_group_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type t'//nl// &
        'integer,allocatable::x(:)'//nl//'real(8),allocatable::y(:,:)'//nl// &
        'character(:),allocatable::text(:)'//nl//'character(:),allocatable::label(:)'//nl//'end type'//nl//'end module'//nl// &
        'program main'//nl//'use m'//nl//'type(t)::a,b'//nl//'integer :: n'//nl//'n=4'//nl// &
        'allocate(a%x(2),a%y(-1:2,3),b%x(5))'//nl// &
        'allocate(character(len=n+1)::a%text(2),b%label(3),b%text(1))'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,k,a,b,temp
    do j=0,9
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'component allocation group fixture did not parse'
        end if
        a=0;b=0
        do k=1,p%nc
            if(p%code(k)%op/=op_allocate.or.p%code(k)%d/=1)cycle
            if(p%code(k)%b==0)then
                a=k
            else
                b=k
            end if
        end do
        if(min(a,b)<1)error stop 'component group metadata missing'
        select case(j)
        case(1)
            p%code(a+2)%symbol=p%code(a)%symbol
        case(2)
            temp=p%code(a+2)%symbol
            p%code(a+2)%symbol=p%code(a)%symbol
            p%code(a)%symbol=temp
        case(3)
            p%code(a+2)%d=2
        case(4)
            p%code(a+1)%target=p%code(a)%target-1
        case(5)
            p%code(a+2)%items(2)=p%code(a)%items(2)
        case(6)
            p%code(b+1)%b=0
        case(7)
            p%code(b:b+2)%b=p%code(b)%items(2)
        case(8)
            p%code(b+1)%component=p%code(b)%component
        case(9)
            p%code(a+1)%component=0
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(j==0))then
            print *, 'Unexpected grouped allocation frontend result',j,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 10 grouped component allocation frontend checks'
end program
