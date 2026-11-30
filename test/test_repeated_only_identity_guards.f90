! SPDX-License-Identifier: MIT
program test_repeated_only_identity_guards
    use fi_ir, only: program_t,diagnostic_t,valid_use_renames
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character,parameter::nl=achar(10)
    character(*),parameter::source= &
        'module m'//nl// &
        'implicit none'//nl// &
        'private'//nl// &
        'public :: value, retained'//nl// &
        'integer,parameter :: retained=8'//nl// &
        'interface value'//nl// &
        'module procedure from_scalar,from_vector'//nl// &
        'end interface'//nl// &
        'contains'//nl// &
        'integer function from_scalar(x) result(y)'//nl// &
        'integer,intent(in)::x'//nl// &
        'y=x+1'//nl// &
        'end function'//nl// &
        'integer function from_vector(x) result(y)'//nl// &
        'integer,intent(in)::x(:)'//nl// &
        'y=sum(x)'//nl// &
        'end function'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use m, only:value'//nl// &
        'use m, only:value, retained'//nl// &
        'print *,value(2),retained'//nl// &
        'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::j,s,t

    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent source')
    call expect(p%nu==2.and.p%ng==1,'retain both source directives and one canonical generic')
    call expect(p%use_lines(1)/=p%use_lines(2),'distinct source occurrences')

    q=p
    q%generics(1)%is_public=.false.
    call expect(.not.valid_use_renames(q),'reject private original despite identical repeated spelling')

    q=p
    s=0
    do j=1,p%ns
        if(p%symbols(j)%name=='retained')s=j
    end do
    call expect(s/=0,'second named symbol exists')
    if(.not.allocated(q%only_rename_symbols))allocate(q%only_rename_symbols(size(q%only_names,1),size(q%only_names,2)),source=0)
    q%only_rename_symbols(1,2)=s
    call expect(.not.valid_use_renames(q),'reject same local spelling targeting a different declaration')

    q=p
    q%use_only(1)=.false.
    call expect(.not.valid_use_renames(q),'reject wildcard duplicate edge')

    q=p
    t=q%use_lines(2)
    q%use_lines(2)=q%use_lines(1)
    q%use_lines(1)=t
    call expect(valid_use_renames(q),'rows independently legal after forged line swap')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'reject shifted source occurrence of different only-list')

    print '(a)', 'PASS: repeated direct USE ONLY identity and four guards'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print '(a)',message
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
