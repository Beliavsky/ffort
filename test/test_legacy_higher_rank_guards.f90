! SPDX-License-Identifier: MIT
program test_legacy_higher_rank_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: d
    type(program_t) :: p
    integer :: trial,f,j,pc,n,target,outside,load,nchecks
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program native_case'//nl//'implicit none'//nl// &
        'real(8)::a(7:8,9:10,-4:-3),y(-4:-3,4:5,8:9)'//nl// &
        'a=123.0_8'//nl//'y=-45.0_8'//nl// &
        'call edit(a,-1,0,y)'//nl// &
        'if(y(-4,4,8)/=124.0_8.or.y(-3,4,8)/=-45.0_8) error stop'//nl// &
        'end program native_case'//nl//'subroutine edit(a,n,m,y)'//nl//'implicit none'//nl// &
        'integer::n'//nl//'integer::m'//nl//'real(8)::a(2,2,n:m),y(2,2,n:m)'//nl// &
        'y(1,1,n)=a(2,1,m)+1.0_8'//nl//'end subroutine edit'
    nchecks=0
    do trial=0,8
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0;load=0
        do j=1,p%np
            if(standalone_external_subroutine(p%procedures(j)))f=j
        end do
        call expect(f>0,'provider')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
        end do
        call expect(pc>0,'call')
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_element.and.p%expressions(j)%scope==f)load=j
        end do
        call expect(load>0,'third-axis element')
        n=p%procedures(f)%args(2)
        target=p%procedures(f)%args(4)
        outside=p%expressions(p%code(pc)%items(4))%symbol
        select case(trial)
        case(1);p%symbols(n)%intentless_lead=.false.
        case(2);p%symbols(target)%upper_bound3=11
        case(3);p%symbols(target)%intentless_effect=1
        case(4);p%symbols(target)%upper_expr3=0
        case(5);p%code(pc)%items(1)=p%code(pc)%items(4)
        case(6);p%expressions(load)%third=0
        case(7);p%symbols(outside)%is_target=.true.
        case(8);p%symbols(outside)%upper_bound3=10
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime metadata/effect/owner proof')
    end do
    print *, 'PASS: legacy higher-rank numeric proofs:',nchecks
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        nchecks=nchecks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'legacy higher-rank native guard validation failed'
    end subroutine
end program
