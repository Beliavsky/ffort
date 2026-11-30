! SPDX-License-Identifier: MIT
program test_legacy_numeric_prefix_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t)::d
    type(program_t)::p
    integer::trial,f,j,pc,n,target,nchecks
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program sample'//nl//'implicit none'//nl// &
        'integer(8)::a(-2:2),u(-3:3)'//nl//'integer::length'//nl// &
        'length=3'//nl//'a=9007199254740995_8'//nl//'u=-23_8'//nl// &
        'call emit_prefix(a,length,u)'//nl// &
        'if(u(-3)/=9007199254740996_8.or.u(-2)/=-23_8.or.u(0)/=-23_8) error stop'//nl// &
        'end program sample'//nl//'subroutine emit_prefix(x,n,z)'//nl//'implicit none'//nl// &
        'integer::n'//nl//'integer(8)::x(n),z(n)'//nl//'z(1)=x(2)+1_8'//nl//'end subroutine emit_prefix'
    nchecks=0
    do trial=0,6
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0
        do j=1,p%np
            if(standalone_external_subroutine(p%procedures(j)))f=j
        end do
        call expect(f>0,'provider')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
        end do
        call expect(pc>0,'ordinary call')
        n=p%procedures(f)%args(2);target=p%procedures(f)%args(3)
        select case(trial)
        case(1);p%symbols(n)%intentless_lead=.false.
        case(2);p%symbols(n)%is_target=.true.
        case(3);p%symbols(target)%intentless_effect=1
        case(4);p%symbols(target)%upper_bound=11
        case(5);p%code(pc)%items(1)=p%code(pc)%items(3)
        case(6);p%symbols(target)%lower_bound=-2
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime geometry/effect/alias proof')
    end do
    print *, 'PASS: legacy numeric prefix checks:',nchecks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        nchecks=nchecks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'legacy numeric prefix validation failed'
    end subroutine
end program
