! SPDX-License-Identifier: MIT
program test_external_matrix_line_read_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,pc,leaf,counters(2),limits(2),axis,depth,fixed
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program matrix_line'//nl//'implicit none'//nl// &
        'integer::a(3,4),i,j,n,stat'//nl//'open(17,file="test.dat",status="old")'//nl// &
        'read(17,*) n'//nl//'do i=1,2'//nl//'read(17,*,iostat=stat) (a(i,j),j=1,n)'//nl// &
        'end do'//nl//'end program'
    do i=0,5
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse compiler input')
        pc=0
        do j=1,prog%nc
            if(prog%code(j)%op/=op_read_external)cycle
            if(valid_external_array_input_do(prog,prog%code(j),leaf,counters,limits,axis,depth,fixed))pc=j
        end do
        call expect(pc/=0.and.axis==2.and.depth==1.and.fixed==prog%expressions(leaf)%left,'row and counters anchored')
        select case(i)
        case(1)
            prog%expressions(fixed)%symbol=counters(1)
        case(2)
            prog%expressions(fixed)%parenthesized=.true.
        case(3)
            prog%expressions(fixed)%symbol=prog%expressions(prog%code(pc)%b)%symbol
        case(4)
            prog%symbols(prog%expressions(leaf)%symbol)%is_target=.true.
        case(5)
            prog%expressions(fixed)%scope=1
        end select
        call expect(valid_external_array_input_do(prog,prog%code(pc)).eqv.(i==0),'independent IR proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source verifier')
    end do
    print *, 'PASS: external row READ and five malformed subscript or owner proofs'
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
