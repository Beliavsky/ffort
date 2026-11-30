! SPDX-License-Identifier: MIT
program test_mixed_record_projection_guards
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src= &
     'module rows_m'//nl// &
     'implicit none'//nl// &
     'type :: row'//nl// &
     'character(5) :: tag="item"'//nl// &
     'real(8) :: weight=0.5_8, other=1.0_8'//nl// &
     'end type'//nl// &
     'contains'//nl// &
     'subroutine update(rows)'//nl// &
     'type(row),intent(inout)::rows(:)'//nl// &
     'rows%weight=rows%weight+2.0_8'//nl// &
     'end subroutine'//nl// &
     'end module'//nl// &
     'program sample'//nl// &
     'use rows_m'//nl// &
     'implicit none'//nl// &
     'type(row),allocatable :: rows(:)'//nl// &
     'allocate(rows(1))'//nl// &
     'call update(rows)'//nl// &
     'end program'
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: r,i,s,c,pc,actual_field,other_field
    call parse_subset(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'could not parse maintained guard source'
    end if
    call verify_frontend(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'could not verify maintained guard source'
    end if
    r=0;pc=0
    do i=1,prog%ne
        if(prog%expressions(i)%kind==ex_mixed_record_real_projection)r=i
    end do
    do i=1,prog%nc
        if(prog%code(i)%op==op_assign_mixed_record_real_projection)pc=i
    end do
    if(min(r,pc)<1)error stop 'guard roots missing'
    if(.not.valid_mixed_record_real_projection(prog,r,s,actual_field))error stop 'positive projection proof differs'
    if(.not.valid_mixed_record_real_projection_store(prog,prog%code(pc)))error stop 'positive store proof differs'
    other_field=actual_field+1
    prog%expressions(r)%symbol=other_field
    if(.not.valid_mixed_record_real_projection(prog,r))error stop 'wrong source field should be type-valid'
    call verify_frontend(src,prog,diag)
    if(diag%code==0)error stop 'source adapter accepted a forged same-kind field'
    prog%expressions(r)%symbol=actual_field
    prog%expressions(r)%right=prog%expressions(r)%left
    if(valid_mixed_record_real_projection(prog,r))error stop 'forged projection metadata validated'
    diag=diagnostic_t()
    call execute_program(prog,diag)
    if(diag%code/=2)error stop 'runtime accepted forged projection metadata'
    prog%expressions(r)%right=0
    c=prog%code(pc)%component
    prog%code(pc)%component=1
    if(valid_mixed_record_real_projection_store(prog,prog%code(pc)))error stop 'non-REAL field write validated'
    diag=diagnostic_t()
    call execute_program(prog,diag)
    if(diag%code/=2)error stop 'runtime accepted a projection write to CHARACTER'
    prog%code(pc)%component=c
    print '(a)','PASS: mixed record projection source and runtime guards'
end program
