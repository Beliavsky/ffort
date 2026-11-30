! SPDX-License-Identifier: MIT
program test_inferred_local_dimension_guards
    use fi_ir, only: program_t, diagnostic_t, ty_integer, ty_real, valid_standalone_dimension_metadata
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character,parameter :: nl=achar(10)
    character(*),parameter :: source= &
        'module m'//nl// &
        'integer, parameter :: wp=8'//nl// &
        'contains'//nl// &
        'subroutine apply()'//nl// &
        'implicit real(wp) (a-h,o-z)'//nl// &
        'dimension den(3), & ! continued dimensions'//nl// &
        '    & tail(-1:0,5:6), indexx(2)'//nl// &
        'den(3)=7.0_wp'//nl// &
        'tail(0,6)=den(3)'//nl// &
        'indexx(2)=3'//nl// &
        'if (tail(0,6)+indexx(2)/=10.0_wp) error stop 1'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use m, only: apply'//nl// &
        'call apply()'//nl// &
        'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::s,t,i,case_id

    call parse_subset(source,p,d)
    call expected(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expected(d%code==0,'source')
    call execute_program(p,d)
    call expected(d%code==0,'execution')
    s=0;t=0
    do i=1,p%ns
        if(p%symbols(i)%name=='tail')s=i
        if(p%symbols(i)%name=='indexx')t=i
    end do
    call expected(s>0.and.t>0,'symbols')
    call expected(p%symbols(s)%implicit_dimension_local.and.p%symbols(t)%implicit_dimension_local,'provenance')
    call expected(p%symbols(s)%typ==ty_real.and.p%symbols(s)%real_kind==8,'scoped mapped REAL')
    call expected(p%symbols(t)%typ==ty_integer.and.p%symbols(t)%real_kind==4,'inherited default INTEGER')
    do case_id=1,6
        bad=p
        select case(case_id)
        case(1)
            bad%symbols(s)%line=bad%symbols(s)%line+1
            bad%symbols(s)%dimension_line=bad%symbols(s)%line
            ! Includes a bound on the same raw line; shifting it too must
            ! still not authorize moving the declaration to another site.
            do i=1,bad%ne
                if(bad%expressions(i)%line==p%symbols(s)%line)bad%expressions(i)%line=bad%expressions(i)%line+1
            end do
        case(2)
            bad%symbols(s)%column=bad%symbols(s)%column+1
            bad%symbols(s)%dimension_column=bad%symbols(s)%column
        case(3)
            bad%symbols(s)%dimension_line=0
            bad%symbols(s)%dimension_column=0
        case(4)
            bad%symbols(s)%real_kind=4
        case(5)
            bad%module_implicit_none(1)=.true.
        case(6)
            bad%symbols(s)%implicit_dimension_local=.false.
        end select
        if(case_id<=2)call expected(valid_standalone_dimension_metadata(bad),'raw source mutation passes structure alone')
        d=diagnostic_t()
        if(case_id<=2)then
            call verify_frontend(source,bad,d)
        else
            call execute_program(bad,d)
        end if
        call expected(d%code/=0,'modified DIMENSION metadata rejected')
    end do
    print '(a)', 'PASS: inferred local DIMENSION source and six guards'
contains
    subroutine expected(pass,message)
        logical,intent(in)::pass
        character(*),intent(in)::message
        if(pass)return
        print '(a)',message
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
