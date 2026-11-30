! SPDX-License-Identifier: MIT
program test_continued_constructor_do_source
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir, only: program_t,diagnostic_t,ex_constructor_do
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('x')
    character(*),parameter :: source= &
       'program sample'//nl//'implicit none'//nl//'integer :: i, item'//nl//'item=2'//nl// &
       'call consume([ (i,i=1,3) ], &'//nl//'             values=[ (item,i=1,3) ])'//nl// &
       'contains'//nl//'subroutine consume(which,values)'//nl// &
       'integer,intent(in)::which(:),values(:)'//nl// &
       'if(sum(which)/=6.or.sum(values)/=6)error stop 1'//nl// &
       'end subroutine'//nl//'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,first,second

    call parse_subset(source,p,diag)
    call need(diag%code==0,'parser accepts the physical continuation')
    call verify_frontend(source,p,diag)
    call need(diag%code==0,'adapter proves both producer+physical occurrences')
    first=0;second=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_constructor_do)cycle
        if(p%expressions(j)%line==5)first=j
        if(p%expressions(j)%line==6)second=j
    end do
    call need(min(first,second)>0,'two distinct physical DO origins')
    bad=p;bad%expressions(second)%line=5
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'forged logical parent line is not physical identity')

    bad=p;bad%expressions(second)%column=bad%expressions(first)%column
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'different sibling column is rejected')

    bad=p
    bad%expressions(second)%line=bad%expressions(first)%line
    bad%expressions(second)%column=bad%expressions(first)%column
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call need(diag%code/=0,'different sibling token location is rejected')
    print '(a)','PASS: three independent physical constructor source-coordinate guards'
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
