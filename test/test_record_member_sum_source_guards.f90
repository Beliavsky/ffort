! SPDX-License-Identifier: MIT
program test_record_member_sum_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module record_m'//nl//'implicit none'//nl// &
        'type :: row'//nl//'real::rate,other'//nl//'real(8)::exact'//nl//'end type'//nl//'contains'//nl// &
        'subroutine reduce(items,spare,total,wide)'//nl//'type(row),intent(in)::items(-3:),spare(:)'//nl// &
        'real,intent(out)::total'//nl//'real(8),intent(out)::wide'//nl// &
        'total=sum(items%rate)+sum(items%rate)'//nl//'wide=sum(items%exact)'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use record_m,only:row,reduce'//nl//'implicit none'//nl// &
        'type(row),allocatable::data(:),unused(:)'//nl//'real::total'//nl//'real(8)::wide'//nl// &
        'allocate(data(0:1),unused(0))'//nl//'data(0)%rate=1.5'//nl//'data(1)%rate=2.5'//nl// &
        'data(0)%exact=10.25_8'//nl//'data(1)%exact=-2.0_8'//nl//'call reduce(data,unused,total,wide)'//nl// &
        "write(*,'(f5.1,1x,f5.2)')total,wide"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,r1,r2,base,spare
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse independent REAL4 and REAL8 projection sums')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest intrinsic, whole lexical owner and exact component')
    r1=0;r2=0;spare=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_record_member_sum.or.p%expressions(j)%real_kind/=4)cycle
        if(r1==0)then
            r1=j
        else
            r2=j
        end if
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='spare')spare=j
    end do
    call expect(min(r1,r2,spare)>0,'source witnesses found')
    base=p%expressions(r1)%left
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(r1)%symbol=2 ! Same type/kind, different independent field
        case(2)
            bad%expressions(base)%symbol=spare ! Same nominal readonly array, wrong owner identity
        case(3)
            bad%expressions(r1)%column=bad%expressions(r2)%column
        case(4)
            bad%expressions(base)%column=bad%expressions(base)%column+1
        case(5)
            bad%expressions(r1)%left=bad%expressions(r2)%left
        case(6)
            bad%expressions(base)%parenthesized=.true.
        case(7)
            bad%expressions(r1)%real_kind=8
        case(8)
            bad%expressions(r1)%rank=1
        end select
        if(trial<=4)call expect(valid_record_member_sum(bad,r1), &
            'test changes source identity rather than the core schema proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject substituted owner, field, occurrence or result metadata')
    end do
    print '(a)','PASS: eight fused record-member SUM source mutations'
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
