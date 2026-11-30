! SPDX-License-Identifier: MIT
program test_continued_gather_actual_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(1), parameter :: nl=achar(10)
    character(*), parameter :: src= &
        'module gather_m'//nl// &
        'implicit none'//nl// &
        'contains'//nl// &
        'subroutine view(names,which)'//nl// &
        'character(1),intent(in)::names(:)'//nl// &
        'integer,intent(in)::which'//nl// &
        'print *, names,which'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program demo'//nl// &
        'use gather_m,only:view'//nl// &
        'implicit none'//nl// &
        'character(1)::names(3)'//nl// &
        'integer::picks(2)'//nl// &
        "names=['a','b','c']"//nl// &
        'picks=[2,1]'//nl// &
        'call view(names(picks), &'//nl// &
        '                picks(1))'//nl// &
        'end program'//nl
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer::j,selector,root
    call parse_subset(src,p,d)
    call expect(d%code==0,'prototype parses')
    call verify_frontend(src,p,d)
    call expect(d%code==0,'same-column sibling identifier is not part of the gather actual')
    root=0
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_gather_rows)root=j
    end do
    call expect(root>0,'one gather root')
    selector=p%expressions(root)%left
    call expect(selector>0,'selector root')
    call expect(p%expressions(selector)%line==17.and.p%expressions(selector)%column==17,'physical source selector')
    p%expressions(selector)%line=18
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    call expect(d%code/=0,'reject forged position from adjacent actual sharing logical column')
    p%expressions(selector)%line=17
    p%expressions(selector)%column=p%expressions(selector)%column+1
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    call expect(d%code/=0,'reject forged physical column')
    print '(a)','PASS: gather actual physical occurrence guards'
contains
    subroutine expect(ok,name)
        logical,intent(in)::ok
        character(*),intent(in)::name
        if(ok)return
        print '(a)', name
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
