! SPDX-License-Identifier: MIT
program test_spread_frontend_metadata
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl// &
        'integer :: a(2)'//nl//'a=[10,20]'//nl// &
        'print *, spread(ncopies=3,source=a,dim=2)'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::m,e,j,tmp
    do m=0,8
        call parse_subset(source,p,d)
        if(d%code/=0)error stop 'SPREAD metadata fixture did not parse'
        e=0
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='spread')e=j
        end do
        if(e==0)error stop 'SPREAD expression not found'
        associate(x=>p%expressions(e))
        select case(m)
        case(1)
            x%rank=1
        case(2)
            x%typ=ty_real
        case(3)
            x%real_kind=8
        case(4)
            x%extent=6
        case(5)
            x%dims(1)=2
        case(6)
            x%intrinsic_mask=7
        case(7)
            tmp=x%args(2);x%args(2)=x%args(3);x%args(3)=tmp
        case(8)
            x%args(3)=x%args(1)
        end select
        end associate
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(m==0))then
            print *, 'Unexpected SPREAD metadata check result',m,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 9 SPREAD frontend metadata checks'
end program
