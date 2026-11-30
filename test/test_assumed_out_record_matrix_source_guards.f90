! SPDX-License-Identifier: MIT
program test_assumed_out_record_matrix_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type cell'//nl//'integer::year'//nl//'integer::day=14'//nl//'end type'//nl// &
        'contains'//nl//'subroutine stamp(mat)'//nl//'type(cell),intent(out)::mat(-2:,4:)'//nl// &
        'integer::i,j'//nl//'i=-2'//nl//'j=4'//nl// &
        'mat(i,j)%year=2026'//nl//"write(*,'(3i5)')size(mat,2),mat(i,j)%year,mat(i,j)%day"//nl// &
        'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:cell,stamp'//nl//'implicit none'//nl// &
        'type(cell),allocatable::primary(:,:),spare(:,:)'//nl// &
        'allocate(primary(-1:0,7:8))'//nl//'allocate(spare(-1:0,7:8))'//nl// &
        'primary(0,8)%day=19'//nl//'call stamp(mat=primary)'//nl// &
        "write(*,'(3i5)')primary(-1,7)%year,primary(0,8)%day,lbound(primary,2)"//nl// &
        'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,i,callee,root,dummy,spare,store
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser meets required plain matrix OUT declaration and call')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently agrees on declaration, actual and component')
    callee=0;spare=0;store=0;dummy=0
    do i=1,p%ns
        if(p%symbols(i)%name=='spare')spare=i
        if(valid_flat_record_matrix_assumed_out_dummy(p,i))dummy=i
    end do
    do i=1,p%nc
        if(p%code(i)%op==op_call)callee=i
        if(p%code(i)%op==op_assign.and.p%code(i)%symbol==dummy.and.p%code(i)%component/=0)store=i
    end do
    call expect(min(callee,spare,store,dummy)>0,'native markers found')
    root=p%code(callee)%items(1)
    call expect(valid_flat_record_matrix_assumed_out_actual(p,root,dummy,0),'exact actual slot recognized')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%symbol=spare
        case(2)
            bad%expressions(root)%column=bad%expressions(root)%column+1
        case(3)
            bad%expressions(root)%parenthesized=.true.
        case(4)
            bad%symbols(dummy)%dummy_intent=3
        case(5)
            bad%symbols(dummy)%is_optional=.true.
        case(6)
            bad%symbols(dummy)%is_allocatable=.true.
        case(7)
            bad%code(store)%b=bad%code(store)%d
        case(8)
            bad%code(store)%component=2
        end select
        if(trial<=2)call expect(valid_flat_record_matrix_assumed_out_actual(bad,root,dummy,0), &
                                'alias/occurrence changed while shared structural rule survives')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged declaration, actual binding or indexed field')
    end do
    print '(a)','PASS: eight assumed-shape record matrix OUT source mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
