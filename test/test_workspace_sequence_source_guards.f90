! SPDX-License-Identifier: MIT
program test_workspace_sequence_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module bank_m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine consume(n,left,right)'//nl//'integer,intent(in)::n'//nl// &
        'real,intent(inout)::left(n)'//nl//'real,intent(inout)::right(*)'//nl// &
        'left(n)=left(n)+1'//nl//'right(1)=right(1)+2'//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use bank_m,only:consume'//nl//'implicit none'//nl// &
        'real::bank(-1:5),spare(-1:5)'//nl//'integer::first,count_'//nl// &
        'bank=[1.,2.,3.,4.,5.,6.,7.]'//nl//'spare=0.0'//nl//'first=-1'//nl//'count_=2'//nl// &
        'call consume(n=count_,left=bank(first), & ! first disjoint window'//nl// &
        '             right=bank(first+3))'//nl//"write(*,'(7f5.1)')bank"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,pc,spare,left,right,proc
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse scalar element actuals to finite and assumed-size windows')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independently check both source keyword slots and array element bindings')
    pc=0;spare=0
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='spare')spare=j
    end do
    call expect(min(pc,spare)>0,'call and same-geometry alternate array present')
    left=p%code(pc)%items(2);right=p%code(pc)%items(3);proc=p%code(pc)%symbol
    call expect(valid_workspace_sequence_actual(p,left,p%procedures(proc)%args(2),0), &
        'same-call finite actual is admitted')
    call expect(valid_workspace_sequence_actual(p,right,p%procedures(proc)%args(3),0), &
        'same-call assumed-size actual is admitted')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(left)%symbol=spare
        case(2)
            bad%expressions(left)%column=bad%expressions(left)%column+1
        case(3)
            bad%expressions(right)%left=bad%expressions(left)%left
        case(4)
            bad%code(pc)%items(2)=right
            bad%code(pc)%items(3)=left
        case(5)
            bad%expressions(right)%parenthesized=.true.
        case(6)
            bad%expressions(left)%kind=ex_variable
        case(7)
            bad%expressions(right)%rank=1
        case(8)
            bad%code(pc)%generic_id=1
        end select
        if(trial<=4)call expect(valid_assumed_size_numeric_call(bad,proc,bad%code(pc)%items,0), &
            'forged occurrence or new window still structurally matches type and ownership')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged type/occurrence/owner/slot or nondirect association')
    end do
    print '(a)','PASS: eight workspace element-sequence source mutations'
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
