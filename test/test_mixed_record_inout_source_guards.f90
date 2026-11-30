! SPDX-License-Identifier: MIT
program test_mixed_record_inout_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module demo_types'//nl// &
        'implicit none'//nl//'type :: row_t'//nl//'integer :: code=1'//nl// &
        'character(6) :: name="ready"'//nl//'end type'//nl//'contains'//nl// &
        'subroutine change(rows,aux,code)'//nl//'type(row_t),intent(inout)::rows(:),aux(:)'//nl// &
        'integer,intent(in) :: code'//nl//'integer :: j,k'//nl//'j=1'//nl//'k=2'//nl// &
        'call probe(rows)'//nl//'rows(j)%code=code'//nl//'end subroutine'//nl// &
        'subroutine probe(rows)'//nl//'type(row_t),intent(in)::rows(:)'//nl// &
        'print "(a)",rows(1)%name'//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use demo_types,only: row_t,change'//nl//'implicit none'//nl// &
        'type(row_t),allocatable :: data(:),peer(:),other(:)'//nl// &
        'allocate(data(2),peer(2),other(2))'//nl// &
        'call change(rows=data,aux=peer,code=other(1)%code)'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,pc,forward,store,actual,scalar,which,other,alt,k,j,ro,rs
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'initial parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'initial independent producer')
    pc=0; forward=0; store=0; alt=0; other=0; k=0
    do j=1,p%nc
        if(p%code(j)%op==op_call)then
            if(p%code(j)%scope==0)then
                pc=j
            else
                forward=j
            end if
        end if
        if(valid_mixed_record_inout_field_store(p,p%code(j)))store=j
    end do
    call expect(min(pc,forward,store)>0,'exact source CALLs and mixed field store')
    actual=p%code(pc)%items(1)
    scalar=p%code(pc)%items(3)
    which=p%procedures(p%code(pc)%symbol)%args(1)
    ro=p%procedures(p%code(forward)%symbol)%args(1)
    rs=p%code(forward)%items(1)
    do j=1,p%ns
        if(trim(p%symbols(j)%name)=='other')other=j
        if(trim(p%symbols(j)%name)=='aux')alt=j
        if(trim(p%symbols(j)%name)=='k')k=j
    end do
    call expect(min(actual,scalar,which,other,k,alt,ro,rs)>0,'source roots and alternate bindings')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%expressions(actual)%symbol=other
        case(2)
            bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(3)
            bad%expressions(bad%code(store)%b)%symbol=k
        case(4)
            bad%symbols(which)%dummy_intent=1
        case(5)
            bad%expressions(actual)%parenthesized=.true.
        case(6)
            bad%expressions(scalar)%parenthesized=.true.
        case(7)
            bad%expressions(rs)%symbol=alt
        end select
        select case(trial)
        case(1,2)
            call expect(valid_mixed_record_inout_actual(bad,actual,which,0),'mutated actual still structurally valid')
        case(3)
            call expect(valid_mixed_record_inout_field_store(bad,bad%code(store)),'alternate selector still structurally valid')
        case(6)
            call expect(.not.flat_record_matrix_out_actual_conflict(bad,bad%code(pc)%symbol,bad%code(pc)%items), &
                'different actual owners bypass early semantic alias fence')
        case(7)
            call expect(valid_assumed_shape_record_actual(bad,rs,ro,bad%code(forward)%scope), &
                'alternate readonly forwarding still structurally valid')
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects forged binding, selector, occurrence, intent or grouping')
    end do
    print '(a)','PASS: seven mixed vector INOUT source association, forwarding, selector, and grouping mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in) :: ok
        character(*),intent(in) :: reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
