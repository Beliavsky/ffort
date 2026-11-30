! SPDX-License-Identifier: MIT
program test_pointer_value_actual_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='module helpers'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine fill(x,y)'//nl//'integer,intent(out)::x(:),y(:)'//nl//'x=21'//nl//'y=51'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use helpers,only:fill'//nl// &
        'implicit none'//nl//'integer,target::owner(-2:5)'//nl//'integer,pointer::left(:),right(:)'//nl// &
        'owner=-7'//nl//'left=>owner(-2:4:2)'//nl//'right=>owner(5:-1:-2)'//nl// &
        'call fill(left(2:3),right(2:3))'//nl// &
        'if(owner(-2)/=-7.or.owner(0)/=21.or.owner(2)/=21.or.owner(1)/=51.or.owner(3)/=51) error stop 13'//nl// &
        'if(size(left)/=4.or.size(right)/=4) error stop 14'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,callee,actual,other,target,dummy,base,trial,j
    trial=0;pc=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parses')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    call require(pc>0,'call identity')
    callee=p%code(pc)%symbol;dummy=p%procedures(callee)%args(1)
    actual=p%code(pc)%items(1);other=p%code(pc)%items(2)
    base=p%expressions(actual)%symbol;target=p%expressions(actual)%right
    call require(valid_pointer_value_actual(p,actual,dummy,0),'baseline proof')
    call execute_program(p,d)
    call require(d%code==0,'writes reach only frozen owner coordinates')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(actual)%right=actual
        case(2)
            bad%expressions(actual)%triplet(2)=.true.
        case(3)
            bad%expressions(target)%rank=1
        case(4)
            bad%expressions(actual)%extent=4
        case(5)
            bad%expressions(actual)%scope=callee
        case(6)
            bad%procedures(callee)%is_elemental=.true.
        case(7)
            bad%symbols(dummy)%is_target=.true.
        case(8)
            bad%symbols(base)%is_saved=.true.
        end select
        call require(.not.valid_pointer_value_actual(bad,actual,dummy,0),'shared guard rejects mutation')
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'independent runtime call path rejects mutation')
    end do
    trial=9
    bad=p
    bad%expressions(other)%symbol=base
    call require(valid_pointer_value_actual(bad,other,p%procedures(callee)%args(2),0),'overlap preserves static slot shape')
    d=diagnostic_t()
    call execute_program(bad,d)
    call require(d%code/=0,'overlapping physical coordinates rejected')
    call require(allocated(d%message),'overlap diagnostic')
    call require(index(d%message,'overlapping actual arguments')>0,'overlap is rejected before running callee')
    print '(a)','PASS: eight malformed pointer-value operands and one physical overlap'
contains
    subroutine require(ok,detail)
        logical,intent(in)::ok
        character(*),intent(in)::detail
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',detail
        if(allocated(d%message))write(*,'(a)')d%message
        stop 1
    end subroutine
end program
