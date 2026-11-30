! SPDX-License-Identifier: MIT
program test_continued_logical_if_pointer_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(1),parameter :: nl=achar(10)
    character(*),parameter :: sample= &
        'module demo_m'//nl// &
        'implicit none'//nl// &
        'interface matrix'//nl// &
        'module procedure one_column'//nl// &
        'end interface'//nl// &
        'contains'//nl// &
        'pure function one_column(input) result(output)'//nl// &
        'real(8),intent(in)::input(:)'//nl// &
        'real(8)::output(size(input),1)'//nl// &
        'output(:,1)=input'//nl// &
        'end function one_column'//nl// &
        'subroutine show(m,v,labels)'//nl// &
        'real(8),intent(in)::m(:,:),v(:)'//nl// &
        'character(3),intent(in)::labels(:)'//nl// &
        'print ''(3(i0,1x),a)'',size(m,2),int(m(2,1)),int(v(1)),labels(1)'//nl// &
        'end subroutine show'//nl// &
        'end module demo_m'//nl// &
        'program main'//nl// &
        'use demo_m,only:matrix,show'//nl// &
        'implicit none'//nl// &
        'real(8),target::x(4)'//nl// &
        'real(8),pointer::first(:),second(:)'//nl// &
        'character(3)::tags(3)'//nl// &
        'logical::enabled'//nl// &
        'integer::pick'//nl// &
        'x=[1.0_8,2.0_8,3.0_8,4.0_8]'//nl// &
        'first=>x(:2)'//nl// &
        'second=>x(3:)'//nl// &
        'tags=[''one'',''two'',''tri'']'//nl// &
        'enabled=.true.'//nl// &
        'pick=2'//nl// &
        'if (enabled) &'//nl// &
        '   call show(matrix(first),second, &'//nl// &
        '             labels=tags([pick]))'//nl// &
        'end program main'//nl
    type(program_t)::p
    type(diagnostic_t)::d
    integer::pc,i,outer,f,inner,s,column,line
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'matched readonly pointer arguments')
    pc=0
    do i=1,p%nc
        if(p%code(i)%op==op_call)pc=i
    end do
    call expect(pc>0,'direct CALL')
    f=p%code(pc)%items(1);outer=p%code(pc)%items(2)
    call expect(p%expressions(f)%kind==ex_user_call,'nested function')
    inner=p%expressions(f)%args(1)
    call expect(p%expressions(inner)%kind==ex_variable,'bare nested argument')
    s=p%expressions(inner)%symbol
    p%expressions(inner)%symbol=p%expressions(outer)%symbol
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'sibling pointer binding cannot impersonate nested pointer')
    p%expressions(inner)%symbol=s
    column=p%expressions(f)%column
    p%expressions(f)%column=p%code(pc)%column
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'outer CALL cannot impersonate nested function token')
    p%expressions(f)%column=column
    line=p%expressions(outer)%line
    p%expressions(outer)%line=line-1
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'continued action requires the actual physical pointer token')
    print '(a)','PASS: continued logical IF pointer source guards'
contains
    subroutine expect(ok,why)
        logical,intent(in)::ok
        character(*),intent(in)::why
        if(ok)return
        print '(a)',why
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
