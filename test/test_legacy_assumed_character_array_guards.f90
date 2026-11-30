! SPDX-License-Identifier: MIT
program test_legacy_assumed_character_array_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: d
    type(program_t) :: p
    integer :: trial,j,f,owner,dummy,pc,len_expr,child,checks
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program a_test'//nl//'implicit none'//nl// &
        'character(5)::a(-2:-1,4:5,8:9)'//nl//'integer::width'//nl// &
        'call edit(a,width)'//nl// &
        "if(width/=5.or.a(-1,4,8)/='xy   ') error stop"//nl//'end program'//nl// &
        'subroutine edit(x,width)'//nl//'implicit none'//nl// &
        'character(len=*)::x(-3:-2,2,3:4)'//nl//'integer,intent(out)::width'//nl// &
        'width=len(x)'//nl//"x(-2,1,3)='xy'"//nl//'end subroutine'
    checks=0
    do trial=0,8
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        f=0;pc=0;len_expr=0
        do j=1,p%np
            if(standalone_external_subroutine(p%procedures(j)))f=j
        end do
        call expect(f>0,'procedure')
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==f)pc=j
        end do
        call expect(pc>0,'call')
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%scope==f.and.p%expressions(j)%op=='len')len_expr=j
        end do
        call expect(len_expr>0,'LEN operand')
        dummy=p%procedures(f)%args(1)
        owner=p%expressions(p%code(pc)%items(1))%symbol
        child=p%expressions(len_expr)%args(1)
        select case(trial)
        case(1);p%symbols(dummy)%character_len=4
        case(2);p%symbols(dummy)%deferred_character=.true.
        case(3);p%symbols(dummy)%intentless_effect=1
        case(4);p%symbols(owner)%is_target=.true.
        case(5);p%symbols(owner)%character_len=6
        case(6);p%expressions(child)%parenthesized=.true.
        case(7);p%expressions(len_expr)%op='len_trim'
        case(8);p%expressions(p%code(pc)%items(1))%character_len=6
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source identity and length')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'runtime proof and descriptor length')
    end do
    print *, 'PASS: legacy assumed-length character array guards:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        checks=checks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'legacy CHARACTER array guard failed'
    end subroutine
end program
