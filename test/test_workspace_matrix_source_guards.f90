! SPDX-License-Identifier: MIT
program test_workspace_matrix_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine update(lead,plausible,ridx,cidx,prefix,matrix)'//nl// &
        'integer,intent(in)::lead,plausible,ridx,cidx'//nl// &
        'real,intent(inout)::prefix(2)'//nl//'real,dimension(lead,*),intent(inout)::matrix'//nl// &
        'prefix(2)=prefix(2)+1'//nl//'matrix(ridx,cidx)=matrix(ridx,cidx)+2'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use m, only:update'//nl// &
        'implicit none'//nl//'real::bank(-2:5), spare(-2:5)'//nl// &
        'bank=[1.,2.,3.,4.,5.,6.,7.,8.]'//nl//'spare=0.'//nl// &
        'call update(lead=2,plausible=2,ridx=1,cidx=2,prefix=bank(-2), & ! finite prefix'//nl// &
        '            matrix=bank(0))'//nl//"write(*,'(8f5.1)')bank"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,f,matrix,lead,alternate,spare,call_pc,store,load,root
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse rank-two assumed-size workspace and scalar slot actual')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest dynamic leading bound, trailing star, both indices and slot')
    matrix=0;alternate=0;spare=0;call_pc=0;store=0;load=0
    do j=1,p%ns
        if(p%symbols(j)%name=='matrix')matrix=j
        if(p%symbols(j)%name=='plausible')alternate=j
        if(p%symbols(j)%name=='spare')spare=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_call)call_pc=j
        if(p%code(j)%op==op_assign.and.p%code(j)%symbol==matrix)store=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_element.and.p%expressions(j)%symbol==matrix)load=j
    end do
    call expect(min(matrix,alternate,spare,call_pc,store,load)>0,'source witnesses found')
    lead=p%symbols(matrix)%upper_expr;f=p%code(call_pc)%symbol
    root=p%code(call_pc)%items(6)
    call expect(workspace_matrix_extent_slot(p,matrix)==1,'leading bound refers to the first actual')
    call expect(valid_workspace_sequence_actual(p,root,matrix,0),'whole source slot accepted as bounded matrix view')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(lead)%symbol=alternate
        case(2)
            bad%expressions(lead)%column=bad%expressions(lead)%column+1
        case(3)
            bad%expressions(root)%symbol=spare
        case(4)
            bad%code(store)%d=bad%code(store)%b
        case(5)
            bad%expressions(load)%right=bad%expressions(load)%left
        case(6)
            bad%symbols(matrix)%upper_bound2=1
        case(7)
            bad%expressions(root)%parenthesized=.true.
        case(8)
            bad%symbols(matrix)%assumed_size=.false.
        end select
        if(trial<=5)call expect(workspace_matrix_extent_slot(bad,matrix)>0.and. &
            valid_assumed_size_numeric_call(bad,f,bad%code(call_pc)%items,0), &
            'same-sized source mutation survives call and dummy shape proofs')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject substituted bound, finite axis, owner, grouping or two-axis selector')
    end do
    print '(a)','PASS: eight rank-two workspace source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
