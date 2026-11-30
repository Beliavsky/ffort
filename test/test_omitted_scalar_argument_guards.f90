! SPDX-License-Identifier: MIT
program test_omitted_scalar_argument_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module sample'//nl//'implicit none'//nl//'contains'//nl// &
       'subroutine write_one(slot,v)'//nl//'integer::slot,v'//nl//'slot=2*v'//nl//'end subroutine'//nl// &
       'integer function inspect(one) result(answer)'//nl//'integer::one'//nl//'answer=one+1'//nl// &
       'end function'//nl//'end module'//nl//'program run_it'//nl//'use sample,only:write_one,inspect'//nl// &
       'implicit none'//nl//'integer::a,b'//nl//'a=13'//nl//'call write_one(a,(a))'//nl// &
       'b=inspect(a)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,pc,other,x,one,fn,dummy_in,dummy_out,k
    character(:),allocatable::text
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse module writable subroutine and readonly function')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest independently')
    pc=0;other=0;fn=0;dummy_in=0;dummy_out=0
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_user_call)fn=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='b')other=j
        if(p%symbols(j)%name=='one')dummy_in=j
        if(p%symbols(j)%name=='slot')dummy_out=j
    end do
    call expect(min(pc,fn,other,dummy_in,dummy_out)>0,'locate exact participants')
    call expect(p%symbols(dummy_in)%dummy_intent==0.and.p%symbols(dummy_in)%intentless_effect==1.and. &
        p%symbols(dummy_out)%dummy_intent==0.and.p%symbols(dummy_out)%intentless_effect==3, &
        'separate source omission and READ/MAY_DEFINE summaries')
    do k=1,6
        bad=p;text=source
        select case(k)
        case(1)
            bad%symbols(dummy_in)%intentless_effect=3
        case(2)
            bad%symbols(dummy_out)%intentless_effect=1
        case(3)
            x=bad%code(pc)%items(2)
            bad%expressions(x)%parenthesized=.false.
        case(4)
            x=bad%code(pc)%items(1)
            bad%expressions(x)%symbol=other
        case(5)
            x=index(text,'(a,(a))')
            text(x:x+6)='(a, a )'
        case(6)
            x=bad%expressions(fn)%args(1)
            bad%expressions(x)%symbol=other
        end select
        d=diagnostic_t()
        call verify_frontend(text,bad,d)
        call expect(d%code/=0,'reject forged effect, role, identity or raw grouping')
    end do
    print '(a)','PASS: six omitted scalar effect and source guard cases'
contains
    subroutine expect(ok,s)
        logical,intent(in)::ok
        character(*),intent(in)::s
        if(ok)return
        write(error_unit,'(a)')s
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
