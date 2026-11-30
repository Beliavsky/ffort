! SPDX-License-Identifier: MIT
program test_legacy_logical_complex_ranks_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: d
    type(program_t) :: p
    integer :: trial,f,j,pc,target,actual,load,lit,nchecks
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program demo'//nl//'implicit none'//nl// &
      'complex(8)::a(4:5,-2:0,8:9),b(8:10,1:2,0:1)'//nl//'logical::flip(-1:1,4:7)'//nl// &
      'flip=.true.'//nl//'call edit(a,b,flip)'//nl// &
      'if(real(a(4,-1,8))/=16777217.0_8.or.aimag(b(9,2,0))/=-5.0_8) error stop'//nl// &
      'if(flip(1,4).or..not.flip(-1,4)) error stop'//nl//'end program demo'//nl// &
      'subroutine edit(x,y,flag)'//nl//'implicit none'//nl// &
      'complex(8)::x(2,2,2),y(2,2,2)'//nl//'logical::flag(2,2)'//nl// &
      'x(1,2,1)=(16777217.0_8,-5.0_8)'//nl//'y(1,1,2)=x(1,2,1)'//nl// &
      'flag(1,2)=.false.'//nl//'end subroutine edit'
    nchecks=0
    do trial=0,8
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0;load=0;lit=0
        do j=1,p%np
            if(standalone_external_subroutine(p%procedures(j)))f=j
        end do
        call expect(f>0,'provider')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
        end do
        call expect(pc>0,'call')
        do j=1,p%ne
            if(p%expressions(j)%scope/=f)cycle
            if(p%expressions(j)%kind==ex_element)load=j
            if(p%expressions(j)%kind==ex_literal.and.p%expressions(j)%typ==ty_complex)lit=j
        end do
        call expect(min(load,lit)>0,'complex literal and rank-three element')
        target=p%procedures(f)%args(2)
        actual=p%expressions(p%code(pc)%items(2))%symbol
        associate(flag=>p%symbols(p%procedures(f)%args(3)))
        select case(trial)
        case(1);p%symbols(target)%real_kind=4
        case(2);p%symbols(actual)%real_kind=4
        case(3);p%symbols(target)%intentless_effect=1
        case(4);p%expressions(load)%third=0
        case(5);p%code(pc)%items(2)=p%code(pc)%items(1)
        case(6);flag%real_kind=8
        case(7);flag%rank=1
        case(8);p%symbols(actual)%is_target=.true.
        end select
        end associate
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime metadata/effect/owner proof')
    end do
    print *, 'PASS: legacy higher-rank logical/complex proofs:',nchecks
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        nchecks=nchecks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'legacy higher-rank logical/complex native guard validation failed'
    end subroutine
end program
