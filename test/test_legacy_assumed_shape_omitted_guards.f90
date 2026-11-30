! SPDX-License-Identifier: MIT
program test_legacy_assumed_shape_omitted_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: d
    type(program_t) :: p
    integer :: trial,n,j,f,pc,actual,dst,branch
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module numeric_case'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine choose(x,y,touch)'//nl//'integer(8)::x(-3:,:,9:),y(8:,-2:,0:)'//nl// &
        'integer,intent(in)::touch'//nl//'if(touch==0)return'//nl//'y(9,-1,1)=x(-2,1,11)+2_8'//nl// &
        'end subroutine'//nl//'end module'//nl//'program native_case'//nl//'use numeric_case'//nl// &
        'integer(8)::x(-5:-4,4:4,0:2),y(2:3,6:8,12:13)'//nl//'x=9_8'//nl// &
        'call choose(x,y,1)'//nl//'call choose(x,y,0)'//nl//'if(y(3,7,13)/=11_8)error stop'//nl//'end program'
    n=0
    do trial=0,7
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0;branch=0
        do j=1,p%np
            if(p%procedures(j)%name=='choose')f=j
        end do
        call expect(f>0,'provider')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
            if(p%code(j)%op==op_branch.and.p%code(j)%scope==f)branch=j
        end do
        call expect(min(pc,branch)>0,'actual and conditional')
        dst=p%procedures(f)%args(2)
        actual=p%expressions(p%code(pc)%items(2))%symbol
        select case(trial)
        case(1);p%symbols(dst)%assumed_shape=.false.
        case(2);p%symbols(dst)%upper_bound3=15
        case(3);p%symbols(dst)%intentless_effect=1
        case(4);p%code(pc)%items(1)=p%code(pc)%items(2)
        case(5);p%symbols(actual)%upper_bound3=17
        case(6);p%code(branch)%target=branch
        case(7);p%symbols(actual)%is_target=.true.
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime ownership/effect')
    end do
    print *, 'PASS: omitted INTENT assumed-shape proofs:',n
contains
    subroutine expect(ok,note)
        logical,intent(in) :: ok
        character(*),intent(in) :: note
        n=n+1
        if(ok)return
        print *,trial,note
        if(allocated(d%message))print *,d%message
        error stop 'omitted assumed-shape guard failed'
    end subroutine
end program
