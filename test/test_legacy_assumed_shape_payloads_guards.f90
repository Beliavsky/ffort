! SPDX-License-Identifier: MIT
program test_legacy_assumed_shape_payloads_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: d
    type(program_t) :: p
    integer :: trial,n,j,f,pc,actual,dst,src,k
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program main'//nl//'implicit none'//nl// &
        'character(5)::x(3:5,7:9),leftover(3:5,7:9)'//nl//'character(2)::y(-4:-1,1:2)'//nl// &
        'complex(8)::z(1:2,4:5,6:8)'//nl//'logical::l(-4:-3,3:4)'//nl//'integer::width'//nl// &
        'x="other"'//nl//'x(4,8)="ABCDE"'//nl//'z=(16777217.0_8,-5.0_8)'//nl//'l=.true.'//nl// &
        'call choose(x,y,z,l,width)'//nl// &
        'if(y(-3,2)/="AB".or.width/=5.or.l(-3,3))error stop'//nl// &
        'if(aimag(z(2,5,7))/=-7.0_8.or.real(z(2,5,7))/=16777217.0_8)error stop'//nl// &
        'contains'//nl//'subroutine choose(a,b,c,flag,width)'//nl// &
        'character(*)::a(-1:,0:),b(4:,7:)'//nl//'complex(8)::c(:,-1:,4:)'//nl// &
        'logical::flag(0:,0:)'//nl//'integer,intent(out)::width'//nl// &
        'width=len(a)'//nl//'b(5,8)=a(0,1)'//nl//'c(2,0,5)=(16777217.0_8,-7.0_8)'//nl//'flag(1,0)=.false.'//nl// &
        'end subroutine'//nl//'end program'
    n=0
    do trial=0,7
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0
        do j=1,p%np
            if(p%procedures(j)%name=='choose')f=j
        end do
        call expect(f>0,'provider')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
        end do
        call expect(pc>0,'actual')
        src=p%procedures(f)%args(1);dst=p%procedures(f)%args(2)
        actual=p%expressions(p%code(pc)%items(2))%symbol
        k=p%procedures(f)%args(3)
        select case(trial)
        case(1);p%symbols(dst)%character_len=2
        case(2);p%symbols(actual)%character_len=4
        case(3);p%symbols(src)%intentless_effect=3
        case(4);p%code(pc)%items(2)=p%code(pc)%items(1)
        case(5);p%symbols(k)%real_kind=4
        case(6);p%symbols(p%procedures(f)%args(4))%real_kind=8
        case(7);p%symbols(actual)%is_target=.true.
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime ownership/effect')
    end do
    print *, 'PASS: omitted INTENT assumed-shape payload proofs:',n
contains
    subroutine expect(ok,note)
        logical,intent(in) :: ok
        character(*),intent(in) :: note
        n=n+1
        if(ok)return
        print *,trial,note
        if(allocated(d%message))print *,d%message
        error stop 'omitted assumed-shape payload guard failed'
    end subroutine
end program
