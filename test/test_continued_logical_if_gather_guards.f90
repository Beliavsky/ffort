! SPDX-License-Identifier: MIT
program test_continued_logical_if_gather_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(1),parameter :: nl=achar(10)
    character(*),parameter :: sample= &
        'module checked_m'//nl// &
        'implicit none'//nl// &
        'contains'//nl// &
        'subroutine show(data,tag)'//nl// &
        'integer,intent(in)::data(:)'//nl// &
        'integer,intent(in)::tag'//nl// &
        'print *,data,tag'//nl// &
        'end subroutine show'//nl// &
        'end module checked_m'//nl// &
        'program main'//nl// &
        'use checked_m,only:show'//nl// &
        'implicit none'//nl// &
        'integer::array(3),pick'//nl// &
        'logical::enabled'//nl// &
        'array=[5,7,9]'//nl// &
        'pick=2'//nl// &
        'enabled=.true.'//nl// &
        'if ((enabled)) &'//nl// &
        '   call show(array([pick]), &'//nl// &
        '                    pick)'//nl// &
        'end program main'//nl
    type(program_t)::p
    type(diagnostic_t)::d
    integer::k,call_pc,root,save_line,selector,source_leaf
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'matched IF and CALL')
    call_pc=0
    do k=1,p%nc
        if(p%code(k)%op==op_call)call_pc=k
    end do
    call expect(call_pc>0,'CALL')
    root=p%code(call_pc)%items(1)
    call expect(p%expressions(root)%kind==ex_gather_rows,'gather root')
    selector=p%expressions(root)%left
    call expect(p%expressions(selector)%kind==ex_constructor,'constructor selector')
    source_leaf=p%expressions(selector)%args(1)
    save_line=p%expressions(source_leaf)%line
    call expect(save_line==19,'selector coordinate physical source')
    p%expressions(source_leaf)%line=20
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'no sibling actual or matched logical coordinate can supply a forged occurrence')
    p%expressions(source_leaf)%line=save_line
    p%code(call_pc)%line=18
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'IF location cannot replace the physical location of CALL')
    print '(a)','PASS: continued logical IF gather source guards'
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
