! SPDX-License-Identifier: MIT
program test_where_vector_gather_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: diag
    type(program_t) :: prog
    integer :: i,j,root,a,s
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program witness'//nl//'implicit none'//nl// &
        'integer::idx(2),table(2),out(2)'//nl//'logical::mask(2)'//nl// &
        'idx=[2,99]'//nl//'table=[11,22]'//nl//'out=0'//nl//'mask=[.true.,.false.]'//nl// &
        'where(mask) out=table(idx+0)'//nl//'if(any(out/=[22,0])) error stop'//nl//'end program'
    do i=0,4
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse synthetic WHERE')
        root=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_gather_rows)root=j
        end do
        call expect(root/=0,'find gather root')
        a=prog%expressions(root)%left;s=prog%expressions(root)%symbol
        select case(i)
        case(1)
            prog%symbols(s)%is_target=.true.
        case(2)
            prog%expressions(a)%right=a
        case(3)
            prog%expressions(a)%op='unknown'
        case(4)
            prog%expressions(root)%parenthesized=.true.
        end select
        call expect(valid_where_vector_gather(prog,root).eqv.(i==0),'independent masked descriptor proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'AST source proof')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'active-cell runtime proof')
    end do
    print *, 'PASS: direct WHERE gather and four forged metadata cases'
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print *,i,': ',label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
