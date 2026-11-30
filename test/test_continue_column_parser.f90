! SPDX-License-Identifier: MIT
program test_continue_column_parser
    use fi_ir
    use fi_parser,only:parse_subset
    implicit none
    character(*),parameter::nl=new_line('a')
    type(program_t)::p
    type(diagnostic_t)::d
    integer::i,g,checks=0
    call accepted('program p'//nl//'continue'//nl//'end program')
    call check(p%code(p%entry_pc)%op==op_continue,'explicit no-op emitted')
    call check(p%code(p%entry_pc)%line==2.and.p%code(p%entry_pc)%column==1,'keyword provenance')
    call accepted('program p'//nl//'integer::continue'//nl//'continue=3'//nl//'end program')
    call check(p%code(p%entry_pc)%op==op_assign,'nonreserved CONTINUE variable')
    call rejected('program p'//nl//'continue 1'//nl//'end program')
    call rejected('program p'//nl//'10 continue'//nl//'end program')
    call rejected('program p'//nl//'named: continue'//nl//'end program')
    call accepted('program p'//nl//'integer::a(2,3),v(2),b(2,2)'//nl//'b=a(:,v)'//nl//'end program')
    g=0
    do i=1,p%ne
        if(p%expressions(i)%kind==ex_gather_rows)g=i
    end do
    call check(g>0,'column gather emitted')
    call check(p%expressions(g)%left==0.and.p%expressions(g)%left2>0.and. &
        p%expressions(g)%left3==0,'column selector operands')
    call check(all(p%expressions(g)%triplet.eqv.[.true.,.false.,.false.]),'column selector axes')
    call rejected('program p'//nl//'integer::a(2,3),v(2),b(2,2)'//nl//'b=a(1:2,v)'//nl//'end program')
    call rejected('program p'//nl//'integer::a(2,3),v(2),b(2,2)'//nl//'b=a(1,v)'//nl//'end program')
    call rejected('program p'//nl//'integer::a(2,3),v(2),b(2,2)'//nl//'b=a(::1,v)'//nl//'end program')
    call rejected('program p'//nl//'integer::a(2,3),b(2,2)'//nl//'real::v(2)'//nl//'b=a(:,v)'//nl//'end program')
    call rejected('program p'//nl//'integer,pointer::a(:,:)'//nl//'integer::v(2),b(2,2)'//nl// &
        'b=a(:,v)'//nl//'end program')
    call accepted('program p'//nl//'integer::a(2,3),v(2)'//nl//'call f((a(:,v)))'//nl//'contains'//nl// &
        'subroutine f(x)'//nl//'integer,intent(in)::x(:,:)'//nl//'end subroutine'//nl//'end program')
    call rejected('program p'//nl//'integer::a(2,3),v(2)'//nl//'call f(a(:,v))'//nl//'contains'//nl// &
        'subroutine f(x)'//nl//'integer,intent(out)::x(:,:)'//nl//'end subroutine'//nl//'end program')
    print *,checks,' CONTINUE/column parser checks passed'
contains
    subroutine accepted(source)
        character(*),intent(in)::source
        call parse_subset(source,p,d)
        call check(d%code==0,'accepted source')
    end subroutine
    subroutine rejected(source)
        character(*),intent(in)::source
        call parse_subset(source,p,d)
        call check(d%code/=0,'rejected source')
    end subroutine
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label,' check ',checks
            if(allocated(d%message))print *,d%message
            stop 1
        end if
    end subroutine
end program
