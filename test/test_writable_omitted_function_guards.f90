! SPDX-License-Identifier: MIT
program test_writable_omitted_function_guards
    use, intrinsic::iso_fortran_env, only:error_unit
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module probe'//nl//'implicit none'//nl//'contains'//nl// &
       'integer function change(x, snapshot) result(rv)'//nl//'integer::x,snapshot'//nl// &
       'x=snapshot+1'//nl//'rv=x+2'//nl//'end function'//nl//'end module'//nl//'program demo'//nl// &
       'use probe,only:change'//nl//'implicit none'//nl//'integer::item,outcome,sentinel'//nl// &
       'item=7'//nl//'outcome=change(item,(item))'//nl//'sentinel=2*item'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::test,pc,pc2,r,x,y,s,other,pos
    character(:),allocatable::text
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse assignment with effectful function')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independently attest plain RHS and caller slots')
    pc=0;pc2=0;other=0
    do x=1,p%nc
        if(p%code(x)%scope/=0.or.p%code(x)%op/=op_assign)cycle
        y=p%code(x)%a
        if(p%expressions(y)%kind==ex_user_call)pc=x
        if(p%expressions(y)%kind==ex_binary)pc2=x
    end do
    do x=1,p%ns
        if(p%symbols(x)%name=='sentinel')other=x
    end do
    call expect(min(pc,pc2,other)>0,'find non-aliased and mutation targets')
    r=p%code(pc)%a;x=p%expressions(r)%args(1);y=p%expressions(r)%args(2)
    s=p%expressions(x)%symbol
    call expect(valid_writable_intentless_function_store(p,p%code(pc),r),'canonical whole RHS')
    do test=1,8
        bad=p;text=source
        select case(test)
        case(1)
            bad%code(pc)%symbol=s ! RESULT assignment itself aliases its modified actual.
        case(2)
            bad%expressions(y)%parenthesized=.false. ! Second live association aliases the first.
        case(3)
            bad%expressions(bad%code(pc2)%a)%left=r ! Hidden use in another expression.
        case(4)
            bad%code(pc2)%a=r ! Duplicate occurrence of the same effectful node.
        case(5)
            bad%symbols(other)%kind_expr=r ! Metadata cannot gain side effects.
        case(6)
            bad%expressions(r)%parenthesized=.true. ! Only complete ungrouped root.
        case(7)
            pos=index(text,'(item,(item))')
            text(pos:pos+12)='(item, item )' ! Valid IR, forged bare actual in source.
        case(8)
            pos=index(text,'outcome=change')
            text(pos:pos+6)='item   ' ! Valid IR, forged assignment target in source.
        end select
        if(test<=6)call expect(.not.valid_intentless_scalars(bad),'reject malformed use in the bounded IR')
        d=diagnostic_t()
        call verify_frontend(text,bad,d)
        call expect(d%code/=0,'reject malformed expression, storage role, or source binding')
    end do
    print '(a)','PASS: eight writable omitted-function occurrence guards'
contains
    subroutine expect(ok,info)
        logical,intent(in)::ok
        character(*),intent(in)::info
        if(ok)return
        write(error_unit,'(a)')info
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
