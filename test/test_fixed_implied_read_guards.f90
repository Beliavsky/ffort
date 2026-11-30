! SPDX-License-Identifier: MIT
program test_fixed_implied_read_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,pc,element,counters(2),limits(2),axis,depth,fixed
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program table_read'//nl//'implicit none'//nl// &
        'integer::a(3,4),i,j,stat'//nl//'character(2)::labels(3)'//nl// &
        'open(17,file="test.dat",status="old")'//nl//'do i=1,3'//nl// &
        'read(17,"(a2,4i3)",iostat=stat) labels(i),(a(i,j),j=1,4)'//nl//'end do'//nl//'end program'
    do i=0,6
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'direct source parses')
        pc=0
        do j=1,prog%nc
            if(prog%code(j)%op/=op_read_external)cycle
            if(valid_external_array_input_do(prog,prog%code(j),element,counters,limits,axis,depth,fixed))pc=j
        end do
        call expect(pc/=0,'find READ proof')
        select case(i)
        case(1)
            prog%code(pc)%format='(a2,4z3)'
        case(2)
            prog%code(pc)%format='(a2,4i3/)'
        case(3)
            prog%code(pc)%items=prog%code(pc)%items(2:2)
        case(4)
            prog%expressions(prog%expressions(prog%code(pc)%items(1))%left)%symbol=counters(1)
        case(5)
            prog%code(pc)%format='(a2,4i4)'
        case(6)
            prog%code(pc)%format='(a2,3i3)'
        end select
        call expect(valid_external_array_input_do(prog,prog%code(pc)).eqv.(i==0.or.i>=5),'verify format and lvalue proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'verify exact source format and items independently')
    end do
    print *, 'PASS: bounded fixed format and six malformed read or source proofs'
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print *, i, ': ', label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
