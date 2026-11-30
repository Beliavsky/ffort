! SPDX-License-Identifier: MIT
program test_record_member_sum_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: row'//nl//'real::v'//nl//'real(kind=8)::spare'//nl//'end type'//nl//'contains'//nl// &
        'subroutine reduce(items,total)'//nl//'type(row),intent(in)::items(-5:)'//nl// &
        'real,intent(out)::total'//nl//'total=sum(items%v)'//nl//'end subroutine'//nl//'end module'//nl// &
        'program example'//nl//'use m'//nl//'implicit none'//nl//'type(row),allocatable::data(:),empty(:)'//nl// &
        'real::total'//nl//'allocate(data(3:5),empty(0))'//nl//'data(3)%v=1.25'//nl// &
        'data(4)%v=-2.0'//nl//'data(5)%v=4.0'//nl//'call reduce(data,total)'//nl// &
        'if(total/=3.25) error stop 1'//nl//'call reduce(empty,total)'//nl// &
        'if(total/=0.0) error stop 2'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,reduction,argument,owner,slot,trial

    trial=0;reduction=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parses')
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_record_member_sum)reduction=j
    end do
    call expect(reduction>0,'fused reduction exists')
    call expect(valid_record_member_sum(p,reduction,owner,slot),'valid proof')
    call expect(slot==1,'first physical primitive field')
    argument=p%expressions(reduction)%left
    call execute_program(p,d)
    call expect(d%code==0,'nonunit allocated input and empty; undefined sibling not read')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(reduction)%symbol=0
        case(2)
            bad%expressions(reduction)%symbol=2
        case(3)
            bad%expressions(reduction)%left=reduction
        case(4)
            bad%expressions(reduction)%scope=0
        case(5)
            bad%expressions(argument)%parenthesized=.true.
        case(6)
            bad%expressions(argument)%rank=2
        case(7)
            bad%symbols(owner)%is_optional=.true.
        case(8)
            bad%symbols(owner)%dummy_intent=3
        end select
        call expect(.not.valid_record_member_sum(bad,reduction),'altered metadata fails proof')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects altered metadata')
    end do
    trial=9
    j=index(source,'data(5)%v=4.0')
    call expect(j>0,'find assignment to remove')
    call parse_subset(source(:j-1)//source(j+len('data(5)%v=4.0'):),bad,d)
    call expect(d%code==0,'undefined selected member parses')
    call execute_program(bad,d)
    call expect(d%code==2,'undefined selected member runtime failure')
    call expect(allocated(d%message),'definedness diagnostic present')
    call expect(index(d%message,'uninitialized record component in SUM')>0,'only selected member checked')
    print '(a)','PASS: record-member SUM value/empty semantics and nine forged or undefined cases'
contains
    subroutine expect(ok,why)
        logical,intent(in)::ok
        character(*),intent(in)::why
        if(ok)return
        write(*,'(a,i0,2a)') 'case ',trial,': ',why
        if(allocated(d%message))write(*,'(a)') d%message
        error stop 1
    end subroutine
end program
