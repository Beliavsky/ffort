! SPDX-License-Identifier: MIT
program test_projected_constructor_guards
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src= &
        'module mixtures'//nl// &
        'implicit none'//nl// &
        'type :: row'//nl// &
        'character(5) :: label="item"'//nl// &
        'real(8) :: spread'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine set_rows(rows,n)'//nl// &
        'type(row),intent(inout)::rows(:)'//nl// &
        'integer,intent(in)::n'//nl// &
        'integer :: j'//nl// &
        'rows%spread=2.0_8*[(j,j=1,n)]'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program demo'//nl// &
        'use mixtures'//nl// &
        'implicit none'//nl// &
        'type(row),allocatable :: rows(:)'//nl// &
        'allocate(rows(2))'//nl// &
        'call set_rows(rows,2)'//nl// &
        'end program'
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,c,d,j,pc,s
    call parse_subset(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'cannot parse projected induction fixture'
    end if
    call verify_frontend(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'cannot verify projected induction fixture'
    end if
    c=0;d=0;pc=0
    do i=1,prog%ne
        if(prog%expressions(i)%kind==ex_constructor)c=i
        if(prog%expressions(i)%kind==ex_constructor_do)d=i
    end do
    do i=1,prog%nc
        if(prog%code(i)%op==op_assign_mixed_record_real_projection)pc=i
    end do
    if(min(c,d,pc)<1)error stop 'projected induction metadata missing'
    if(.not.valid_mixed_record_real_projection_store(prog,prog%code(pc)))error stop 'legitimate projected constructor rejected'
    j=prog%expressions(d)%args(1)
    s=prog%expressions(j)%constructor_owner
    prog%expressions(j)%constructor_owner=0
    call rejected('forged index owner')
    prog%expressions(j)%constructor_owner=s
    prog%expressions(c)%extent=0
    call rejected('forged cached shape')
    prog%expressions(c)%extent=-1
    s=prog%expressions(d)%right
    prog%expressions(d)%right=prog%expressions(d)%left
    call rejected('forged shared bound occurrence')
    prog%expressions(d)%right=s
    print '(a)','PASS: three projected induction metadata guards'
contains
    subroutine rejected(what)
        character(*),intent(in)::what
        if(valid_mixed_record_real_projection_store(prog,prog%code(pc)))then
            print *,what
            error stop 'forged projected induction passed the IR proof'
        end if
        diag=diagnostic_t()
        call execute_program(prog,diag)
        if(diag%code/=2)then
            print *,what
            error stop 'forged projected induction was not rejected at runtime'
        end if
    end subroutine
end program
