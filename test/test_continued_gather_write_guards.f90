! SPDX-License-Identifier: MIT
program test_continued_gather_write_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(1),parameter :: nl=achar(10)
    character(*),parameter :: sample= &
        'program demo'//nl// &
        'implicit none'//nl// &
        'character(2) :: names(3)'//nl// &
        'integer :: picks(2), mark, i'//nl// &
        'names=[''AA'',''BB'',''CC'']'//nl// &
        'picks=[3,1]'//nl// &
        'mark=7'//nl// &
        '  write (*,''(i0,1x,4(a,1x))'',advance=''no'') mark,(names(i),i=1,2), &'//nl// &
        '                                     names(picks)'//nl// &
        '  write (*,''(a)'') ''end'''//nl// &
        'end program'//nl
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,selector,root
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'attest top-level gathered item')
    root=0
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_gather_rows)root=j
    end do
    call expect(root>0,'gather root')
    selector=p%expressions(root)%left
    call expect(p%expressions(selector)%line==9.and.p%expressions(selector)%column==44,'expected physical selector')
    p%expressions(selector)%line=8
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'sibling item cannot supply physical source occurrence')
    print '(a)','PASS: continued gather WRITE source guard'
contains
    subroutine expect(ok,name)
        logical,intent(in)::ok
        character(*),intent(in)::name
        if(ok)return
        print '(a)',name
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
