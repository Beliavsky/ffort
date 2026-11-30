! SPDX-License-Identifier: MIT
program test_scoped_implicit_real_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: head='module kinds'//nl//'implicit none'//nl// &
        'integer, parameter :: dp=8, alt=8'//nl//'end module'//nl// &
        'module kernels'//nl//'use kinds, only: wp=>dp, alt'//nl
    character(*),parameter :: routine='contains'//nl//'subroutine run_case(outval)'//nl// &
        'implicit real(kind=wp) (A-H, O-Z)'//nl//'real(wp), intent(out) :: outval'//nl
    character(*),parameter :: body='ALPHA=1.5_wp'//nl//'omega=2.0_wp'//nl// &
        'do INDEX_=1,2'//nl//'alpha=alpha+omega'//nl//'end do'//nl//'outval=ALPHA'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use kernels, only: run_case'//nl// &
        'implicit none'//nl//'real(8)::outval'//nl//'call run_case(outval)'//nl// &
        "write(*,'(f5.1)')outval"//nl//'end program'
    character(*),parameter :: source=head//routine//body
    character(*),parameter :: source_none=head//'implicit none'//nl//routine//'integer :: index_'//nl//body
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,f,alpha,alternate,selector,later,m
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse private implicit REAL/INTEGER locals')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest named kind, exact mapped ranges, and implicit data uses')
    f=0;alpha=0;alternate=0;later=0
    do j=1,p%np
        if(p%procedures(j)%name=='run_case')f=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='alt')alternate=j
        if(p%symbols(j)%name=='alpha')alpha=j
    end do
    call expect(min(f,alpha,alternate)>0,'routine, inferred symbol, and same-kind alternate origin present')
    selector=p%procedures(f)%implicit_real_kind_expr
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_variable.or.p%expressions(j)%symbol/=alpha)cycle
        if(p%expressions(j)%line>p%symbols(alpha)%line)later=j
    end do
    call expect(min(selector,later)>0,'kind and later source occurrence found')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%procedures(f)%implicit_real_column=bad%procedures(f)%implicit_real_column+1
        case(2)
            bad%expressions(selector)%symbol=alternate
        case(3)
            bad%expressions(selector)%column=bad%expressions(selector)%column+1
        case(4)
            bad%symbols(alpha)%line=bad%expressions(later)%line
            bad%symbols(alpha)%column=bad%expressions(later)%column
        case(5)
            bad%expressions(later)%column=bad%expressions(later)%column+1
        case(6)
            bad%symbols(alpha)%is_implicit_procedure_scalar=.false.
        case(7)
            bad%symbols(alpha)%real_kind=4
        end select
        if(trial<=5)call expect(valid_implicit_procedure_metadata(bad),'same-kind or source-shift mutation survives structural metadata')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged directive, named kind source, scalar occurrence or type')
    end do
    trial=8
    call parse_subset(source_none,p,d)
    call expect(d%code==0,'parse inherited NONE with mapped REAL and explicitly declared INTEGER')
    call verify_frontend(source_none,p,d)
    call expect(d%code==0,'attest enclosing module IMPLICIT NONE')
    f=0
    do j=1,p%np
        if(p%procedures(j)%name=='run_case')f=j
    end do
    call expect(f>0,'routine exists under enclosing NONE')
    m=p%procedures(f)%module_id
    call expect(p%module_implicit_none(m),'enclosing NONE is represented')
    bad=p;bad%module_implicit_none(m)=.false.
    call expect(valid_implicit_procedure_metadata(bad),'type-compatible but false host policy survives structural metadata')
    d=diagnostic_t()
    call verify_frontend(source_none,bad,d)
    call expect(d%code/=0,'reject forged enclosing module policy')
    print '(a)','PASS: eight scoped IMPLICIT REAL source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
