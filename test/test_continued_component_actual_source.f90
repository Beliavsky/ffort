! SPDX-License-Identifier: MIT
program test_continued_component_actual_source
    use fi_ir, only: diagnostic_t, program_t, ex_user_call, ex_component_element
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
        'module opt'//nl// &
        'implicit none'//nl// &
        'type :: box'//nl// &
        'character(100), allocatable :: cp_flags(:)'//nl// &
        'real(8), allocatable :: strikes(:)'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'real(8) function bs_greek_one(cp_flag,greek,s,x,t,r,v) result(y)'//nl// &
        'character(*), intent(in) :: cp_flag,greek'//nl// &
        'real(8), intent(in) :: s,x,t,r,v'//nl// &
        'y=s+x+t+r+v+len_trim(cp_flag)+len_trim(greek)'//nl// &
        'end function'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use opt'//nl// &
        'implicit none'//nl// &
        'type(box) :: xx'//nl// &
        'integer :: j,itime'//nl// &
        'real(8) :: delta,prices(2),time_left,rate,hedge_vol'//nl// &
        'allocate(xx%cp_flags(2))'//nl// &
        'allocate(xx%strikes(2))'//nl// &
        'xx%cp_flags=''c'''//nl// &
        'xx%strikes=3'//nl// &
        'j=1'//nl// &
        'itime=2'//nl// &
        'prices=5.0_8'//nl// &
        'time_left=5.0_8'//nl// &
        'rate=1.0_8'//nl// &
        'hedge_vol=2.0_8'//nl// &
        '            delta     = bs_greek_one(xx%cp_flags(j),"delta",prices(itime),xx%strikes(j), &'//nl// &
        '                        time_left,rate,hedge_vol)'//nl// &
        'print ''(f5.1)'',delta'//nl// &
        'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    character(:),allocatable :: source_bad
    character(*),parameter :: continuation='                        time_left'
    integer :: j,f,a,b,line
    call parse_subset(source,p,d)
    call require(d%code==0,'parse continued source witness')
    call verify_frontend(source,p,d)
    call require(d%code==0,'matching retained close')
    f=0
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_user_call)f=j
    end do
    call require(f>0,'find the call root')
    a=p%expressions(f)%args(1)
    b=p%expressions(f)%args(4)
    call require(p%expressions(a)%kind==ex_component_element.and.p%expressions(b)%kind==ex_component_element, &
        'component operands')
    bad=p
    bad%expressions(a)%right=p%expressions(b)%right
    call reject('same spelling but wrong subscript occurrence')
    bad=p
    bad%expressions(a)%column=p%expressions(a)%column+1
    call reject('wrong component token column')
    bad=p
    bad%expressions(a)%line=p%expressions(a)%line+1
    call reject('forged component physical continuation line')
    bad=p
    bad%expressions(a)%parenthesized=.true.
    call reject('grouping spoof')
    line=index(source,continuation)
    call require(line>0,'find continuation indent')
    source_bad=source(:line-1)//'  '//source(line:)
    d=diagnostic_t()
    call parse_subset(source_bad,bad,d)
    call require(d%code==0,'ambiguous continuation is valid Fortran')
    call verify_frontend(source_bad,bad,d)
    call require(d%code==1,'two possible real closing tokens are not silently disambiguated')
    call require(index(d%message,'source owner, component, or subscript occurrence differs')>0, &
        'ambiguity stays a specific source check')
    print '(a)','PASS: one continued close, four forged IR sites, and duplicate close rejection'
contains
    subroutine reject(label)
        character(*),intent(in) :: label
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call require(d%code==1,label)
    end subroutine
    subroutine require(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        if(allocated(d%message))print '(a)',d%message
        error stop label
    end subroutine
end program
