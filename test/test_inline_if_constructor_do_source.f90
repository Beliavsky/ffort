! SPDX-License-Identifier: MIT
program test_inline_if_constructor_do_source
    use, intrinsic :: iso_fortran_env, only:error_unit
    use fi_ir, only:program_t,diagnostic_t,ex_constructor_do
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('x')
    character(*),parameter :: source= &
       'program sample'//nl//'implicit none'//nl//'integer :: i, item'//nl//'item=2'//nl// &
       'if (item>0) &'//nl//'   call consume([ (i,i=1,3) ], &'//nl// &
       '                 values=[ (item,i=1,3) ])'//nl// &
       '   call consume([ (i,i=1,3) ], &'//nl//'                 values=[ (item,i=1,3) ])'//nl// &
       'contains'//nl//'subroutine consume(which,values)'//nl// &
       'integer,intent(in)::which(:),values(:)'//nl// &
       'if(sum(which)/=6.or.sum(values)/=6)error stop 1'//nl// &
       'end subroutine'//nl//'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,first,wrapped,ordinary

    call parse_subset(source,p,diag)
    call need(diag%code==0,'parser accepts physical continued action')
    call verify_frontend(source,p,diag)
    call need(diag%code==0,'adapter proves exact continued action slots and ordinary control')
    first=0;wrapped=0;ordinary=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_constructor_do)cycle
        select case(p%expressions(j)%line)
        case(6);first=j
        case(7);wrapped=j
        case(9);ordinary=j
        end select
    end do
    call need(min(first,wrapped,ordinary)>0,'three different physical DO origins')
    call need(p%expressions(wrapped)%column==p%expressions(ordinary)%column,'non-IF sibling has the same column')
    bad=p;bad%expressions(wrapped)%line=5
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'IF logical head is not a physical constructor occurrence')

    bad=p
    bad%expressions(wrapped)%line=bad%expressions(first)%line
    bad%expressions(wrapped)%column=bad%expressions(first)%column
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'sibling actual constructor cannot substitute for verified actual')

    bad=p;bad%expressions(wrapped)%line=bad%expressions(ordinary)%line
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'matched column outside the logical IF cannot substitute')

    bad=p;bad%expressions(ordinary)%line=bad%expressions(wrapped)%line
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'ordinary CALL cannot borrow a physical IF occurrence')
    print '(a)','PASS: four exact conditional and ordinary constructor source-coordinate guards'
contains
    subroutine need(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(a)')what
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
