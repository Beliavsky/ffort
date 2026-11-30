! SPDX-License-Identifier: MIT
program test_legacy_explicit_triplet_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: trial,j,f,pc,root,other,s,checks
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program native_sections'//nl//'implicit none'//nl// &
        'integer(8)::a(-2:0,5:8),b(2,-2:3)'//nl// &
        'a=9007199254740995_8'//nl//'b=-2_8'//nl// &
        'call edit(a(-1,8:5:-1),b(1,-2:3:2))'//nl// &
        'if(b(1,0)/=9007199254740996_8.or.b(1,-2)/=-2_8.or.b(2,0)/=-2_8) error stop'//nl// &
        'end program'//nl//'subroutine edit(x,y)'//nl//'implicit none'//nl// &
        'integer(8)::x(2),y(2)'//nl//'y(2)=x(2)+1_8'//nl//'end subroutine'
    checks=0
    do trial=0,8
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
        call expect(pc>0,'CALL')
        root=p%code(pc)%items(2)
        other=p%code(pc)%items(1)
        s=p%expressions(root)%symbol
        call expect(p%expressions(root)%kind==ex_section,'section')
        select case(trial)
        case(1);p%expressions(root)%triplet(3)=.true.
        case(2);p%expressions(root)%stride=p%expressions(root)%stride2
        case(3);p%expressions(root)%stride2=root ! selector cycle forbidden
        case(4);p%expressions(root)%parenthesized=.true.
        case(5);p%symbols(s)%is_target=.true.
        case(6);p%expressions(root)%kind=ex_gather_rows
        case(7);p%expressions(root)%extent=1
        case(8);p%code(pc)%items(2)=other ! now two overlapping windows
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0),'native validation or overlap refusal')
    end do
    print *, 'PASS: legacy triplet sequence checks:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        checks=checks+1
        if(ok)return
        print *, trial,label
        if(allocated(d%message)) print *, d%message
        error stop 'legacy explicit triplet assertion'
    end subroutine
end program
