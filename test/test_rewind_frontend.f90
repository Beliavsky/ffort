! SPDX-License-Identifier: MIT
program test_rewind_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program main'//nl//'implicit none'//nl// &
        'integer :: u,s,v'//nl//'u=20'//nl//'v=21'//nl//'rewind u'//nl// &
        'rewind(u)'//nl//'rewind(unit=u,iostat=s)'//nl// &
        'read(u,"(A)",iostat=s)'//nl//'end program'
    character(*),parameter::procedure_source='program p'//nl//'implicit none'//nl// &
        'integer :: u'//nl//'u=20'//nl//'call reset(u)'//nl//'contains'//nl// &
        'subroutine reset(x)'//nl//'integer,intent(in)::x'//nl//'rewind(x)'//nl// &
        'end subroutine'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,k,a,b,r,sym
    do j=0,7
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'REWIND fixture did not parse'
        end if
        a=0;b=0;r=0;sym=0
        do k=1,p%nc
            if(p%code(k)%op==op_rewind.and.a==0)a=k
            if(p%code(k)%op==op_rewind.and.p%code(k)%b/=0)b=k
            if(p%code(k)%op==op_read_external)r=k
        end do
        do k=1,p%ns
            if(p%symbols(k)%name=='v')sym=k
        end do
        if(min(a,b,r,sym)<1)error stop 'REWIND fixture metadata missing'
        select case(j)
        case(1)
            p%code(b)%b=0
        case(2)
            p%code(b)%b=p%code(b)%a
        case(3)
            p%code(a)%b=p%code(b)%b
        case(4)
            p%expressions(p%code(a)%a)%symbol=sym
        case(5)
            allocate(p%code(a)%items(0))
        case(6)
            p%code(r)%format='(I1)'
        case(7)
            deallocate(p%code(r)%items)
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(j==0))then
            print *, 'Unexpected REWIND frontend result',j,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    call parse_subset(procedure_source,p,d)
    if(d%code/=0)error stop 'internal REWIND fixture did not parse'
    call verify_frontend(procedure_source,p,d)
    if(d%code/=0)then
        if(allocated(d%message))print *,d%message
        error stop 'internal REWIND fixture failed frontend verification'
    end if
    k=index(procedure_source,'rewind(x)')
    call parse_subset(procedure_source(:k-1)//'rewind(x,err=10)'//procedure_source(k+9:),p,d)
    if(d%code==0)error stop 'internal REWIND with unsupported ERR accepted'
    print '(a)', 'PASS 10 REWIND frontend metadata checks'
end program
