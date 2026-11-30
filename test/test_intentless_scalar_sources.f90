! Exact source and native ingress checks for intentless ordinary scalar dummies.
program test_intentless_scalar_sources
    use fi_ir, only: program_t, diagnostic_t, ty_integer, ty_real, ex_variable
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character, parameter :: lf=achar(10)
    character(*),parameter :: source=&
        'module m'//lf//&
        '    integer, parameter :: wp=8'//lf//&
        'contains'//lf//&
        '    subroutine apply(&'//lf//&
        '         & n, answer)'//lf//&
        '        implicit real(wp) (a-h,o-z)'//lf//&
        '        answer = answer + n'//lf//&
        '    end subroutine'//lf//&
        'end module'//lf//&
        'program p'//lf//&
        '    use m, only: apply, wp'//lf//&
        '    implicit none'//lf//&
        '    real(wp) :: x'//lf//&
        '    x = 20.0_wp'//lf//&
        '    call apply(2,x)'//lf//&
        '    if (x /= 22.0_wp) error stop 1'//lf//&
        'end program'//lf
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::n,x,r,j

    call parse_subset(source,p,d)
    call okay('parse')
    call verify_frontend(source,p,d)
    call okay('source')
    call execute_program(p,d)
    call okay('run')
    n=0;x=0;r=0
    do j=1,p%ns
        if(p%symbols(j)%name=='n')n=j
        if(p%symbols(j)%name=='answer')x=j
    end do
    if(n==0.or.x==0)error stop 'required formal not found'
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_variable.and.p%expressions(j)%symbol==n)r=j
    end do
    if(r==0)error stop 'required expression not found'
    if(.not.p%symbols(n)%intentless_scalar_implicit.or..not.p%symbols(x)%intentless_scalar_implicit)error stop 'missing provenance'
    if(p%symbols(n)%typ/=ty_integer.or.p%symbols(x)%typ/=ty_real.or.p%symbols(x)%real_kind/=8)error stop 'wrong inherited type'
    if(p%symbols(n)%dummy_intent/=0.or.p%symbols(x)%dummy_intent/=0)error stop 'invented written INTENT'
    if(p%symbols(n)%intentless_effect/=1.or.p%symbols(x)%intentless_effect/=3)error stop 'wrong effect'

    q=p
    q%symbols(n)%column=q%symbols(n)%column+1
    call verify_frontend(source,q,d)
    call rejected('forged header column')

    q=p
    q%expressions(r)%column=q%expressions(r)%column+1
    call verify_frontend(source,q,d)
    call rejected('forged body identifier')

    q=p
    q%symbols(x)%intentless_effect=1
    call execute_program(q,d)
    call rejected('forged read-only cache')

    q=p
    q%symbols(n)%dummy_intent=1
    call execute_program(q,d)
    call rejected('forged written INTENT')

    q=p
    q%procedures(p%symbols(n)%scope)%module_id=huge(1)
    q%nm=huge(1)
    call execute_program(q,d)
    call rejected('forged invalid module')
    print '(a)', 'PASS'
contains
    subroutine okay(label)
        character(*),intent(in)::label
        if(d%code/=0)then
            print '(3a)',label,': ',d%message
            error stop 1
        end if
    end subroutine
    subroutine rejected(label)
        character(*),intent(in)::label
        if(d%code==0)then
            print '(2a)',label,': unexpectedly accepted'
            error stop 2
        end if
        d=diagnostic_t()
    end subroutine
end program
