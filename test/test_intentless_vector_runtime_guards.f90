! SPDX-License-Identifier: MIT
program test_intentless_vector_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine edit(x)'//nl//'integer :: x'//nl//'dimension x(*)'//nl// &
        'x(2)=x(2)+2'//nl//'x(4)=77'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:edit'//nl//'implicit none'//nl// &
        'integer :: bank(-3:1)'//nl//'bank(-2)=20'//nl//'bank(-1)=41'//nl//'bank(1)=75'//nl// &
        'call edit(bank)'//nl//'if(bank(-2)/=22.or.bank(-1)/=41.or.bank(0)/=77.or.bank(1)/=75) error stop 3'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,formal,caller,f,j,trial
    trial=0;pc=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parses')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    call expect(pc>0,'direct CALL found')
    f=p%code(pc)%symbol
    formal=p%procedures(f)%args(1)
    caller=p%expressions(p%code(pc)%items(1))%symbol
    call expect(p%symbols(formal)%dummy_intent==0,'no declared INTENT invented')
    call expect(p%symbols(formal)%intentless_effect==3,'writable typed leaf proved')
    call expect(valid_intentless_vectors(p),'valid baseline metadata')
    call execute_program(p,d)
    call expect(d%code==0,'partial dirty copyback respects untouched defined and undefined entries')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%symbols(formal)%intentless_effect=1
        case(2)
            bad%symbols(formal)%intentless_effect=2
        case(3)
            bad%symbols(formal)%dummy_intent=3
        case(4)
            bad%symbols(formal)%intentless_vector=.false.
        case(5)
            bad%symbols(formal)%dimension_column=0
        case(6)
            bad%symbols(caller)%is_target=.true.
        case(7)
            bad%procedures(f)%is_recursive=.true.
        case(8)
            bad%code(pc)%generic_id=1
        end select
        call expect(.not.valid_intentless_vectors(bad),'reject forged metadata')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime stopped forged metadata before execution')
    end do
    print '(a)','PASS: typed intentless dirty copyback and eight malformed metadata cases'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a,i0,2a)','case ',trial,': ',what
        if(allocated(d%message)) print '(a)',d%message
        error stop 1
    end subroutine
end program
