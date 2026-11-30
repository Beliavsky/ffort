! SPDX-License-Identifier: MIT
program test_associate_frontend_metadata
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='program p'//nl//'implicit none'//nl// &
        'integer :: m(-1:1)'//nl//'m=[1,2,3]'//nl// &
        'associate (whole=>m, rebased=>m(:), snapshot=>m(0)+8)'//nl// &
        'whole(-1)=snapshot'//nl//'print *,rebased(1),snapshot'//nl// &
        'end associate'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::m,s,e
    do m=0,7
        call parse_subset(src,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'ASSOCIATE metadata fixture did not parse'
        end if
        s=p%blocks(1)%associate_symbols(1)
        e=p%blocks(1)%associate_selectors(1)
        select case(m)
        case(1)
            p%symbols(s)%rank=2
        case(2)
            p%symbols(s)%typ=ty_real
        case(3)
            p%symbols(s)%lower_bound=1
        case(4)
            p%symbols(s)%is_pointer=.true.
        case(5)
            p%expressions(e)%parenthesized=.true.
        case(6)
            p%blocks(1)%associate_selectors(1)=p%blocks(1)%associate_selectors(2)
        case(7)
            p%blocks(1)%associate_selectors(1)=p%blocks(1)%associate_selectors(3)
        end select
        call verify_frontend(src,p,d)
        if((d%code==0).neqv.(m==0))then
            print *, 'Unexpected ASSOCIATE metadata check result',m,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 8 ASSOCIATE frontend metadata checks'
end program
