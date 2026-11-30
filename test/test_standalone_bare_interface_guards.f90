! SPDX-License-Identifier: MIT
program test_standalone_bare_interface_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source=&
        'module ext_api'//nl//'interface erf'//nl//'function shifted(x)'//nl// &
        'real, intent(in) :: x(:)'//nl//'real :: shifted(size(x))'//nl// &
        'end function'//nl//'end interface'//nl//'end module'//nl// &
        'function shifted(x)'//nl//'implicit none'//nl//'real, intent(in) :: x(:)'//nl// &
        'real :: shifted(size(x))'//nl//'shifted=x+2.0'//nl//'end function'//nl// &
        'function wrapper(x)'//nl//'use ext_api'//nl//'implicit none'//nl// &
        'real, intent(in) :: x(:)'//nl//'real :: wrapper(size(x))'//nl// &
        'wrapper=erf(x)'//nl//'end function'//nl// &
        'program p'//nl//'implicit none'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: f,g,r,u,s

    call parse_subset(source,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(source,good,diag)
    call expect(diag%code==0,'verify')
    f=2
    r=good%code(good%procedures(f)%first)%a
    g=standalone_local_generic(good,f,'erf')
    call expect(g>0.and.good%expressions(r)%generic_id==g,'use-associated generic')
    call expect(standalone_bare_interface_name(good,f,'erf'),'prototype visibility')
    u=1
    call expect(good%use_scopes(u)==f.and..not.good%use_only(u),'bare use occurrence')

    bad=good
    bad%expressions(r)%kind=ex_call
    bad%expressions(r)%symbol=0
    bad%expressions(r)%generic_id=0
    bad%expressions(r)%op='erf'
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call expect(diag%code/=0,'reject replacing a source generic with intrinsic IR')

    bad=good
    bad%use_only(u)=.true.
    call expect(standalone_local_generic(bad,f,'erf')==0,'empty ONLY cannot resolve generic')
    call expect(.not.standalone_bare_interface_name(bad,f,'erf'),'empty ONLY does not import prototype')
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call expect(diag%code/=0,'reject removing the exact source USE')

    bad=good
    s=bad%procedures(f)%args(1)
    bad%symbols(s)%name='erf'
    call expect(standalone_local_generic(bad,f,'erf')==-1,'reject local object conflict')

    bad=good
    bad%procedures(1)%module_id=1
    call expect(.not.standalone_bare_interface_module(bad,1),'reject module procedure in the interface-only lane')
    bad=good
    bad%use_scopes(u)=-1
    call expect(.not.standalone_bare_interface_module(bad,1),'reject module re-export in the interface-only lane')
    print '(a)','PASS: bare interface binding and five forged cases'
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print '(a)',label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
