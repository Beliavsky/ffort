! SPDX-License-Identifier: MIT
program test_pointer_section_association_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer,target::v(4)'//nl//'integer,pointer::base(:),view_a(:),view_b(:)'//nl// &
        'integer::i'//nl//'v=[1,2,3,4]'//nl//'base=>v'//nl// &
        'loop_outer: do i=1,2'//nl// &
        '  view_a => base( & ! continue the rank-one triplet'//nl//'     :i)'//nl// &
        '  view_b => base(:i)'//nl// &
        '  print *,size(view_a),size(view_b)'//nl//'end do loop_outer'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,i,first,second,r1,r2,b1,s1,s2
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser admits continued and ordinary active-loop selector statements')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently verifies both association sites')
    first=0;second=0
    do i=1,p%nc
        if(.not.valid_pointer_section_association(p,p%code(i)))cycle
        if(first==0)then
            first=i
        else
            second=i
        end if
    end do
    call expect(min(first,second)>0,'both bounded association IR sites available')
    r1=p%code(first)%a;r2=p%code(second)%a;b1=p%expressions(r1)%right
    s1=p%code(first)%symbol;s2=p%code(second)%symbol
    call expect(min(b1,s1,s2)>0.and.s1/=s2,'distinct destination bindings and scalar upper bound')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%code(second)%symbol=s1
        case(2)
            bad%code(second)%a=r1
        case(3)
            bad%expressions(r2)%right=b1
        case(4)
            bad%expressions(r2)%symbol=s1
        case(5)
            bad%code(second)%column=bad%code(second)%column+1
        case(6)
            bad%expressions(r2)%column=bad%expressions(r2)%column+1
        case(7)
            bad%expressions(r2)%parenthesized=.true.
        end select
        if(trial<7)call expect(valid_pointer_section_association(bad,bad%code(second)), &
                               'corruption still passes shared structural predicate')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'forged LHS, RHS, selector occurrence or grouping rejected')
    end do
    print '(a)','PASS: seven pointer section association source guard mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
