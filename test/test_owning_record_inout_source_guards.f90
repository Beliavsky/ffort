! SPDX-License-Identifier: MIT
program test_owning_record_inout_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module demo_types'//nl// &
        'implicit none'//nl//'type :: row_t'//nl//'integer :: code=1'//nl// &
        'real(8),allocatable :: a(:),b(:)'//nl//'end type'//nl//'contains'//nl// &
        'subroutine manage(rows,code)'//nl//'type(row_t),allocatable,intent(inout)::rows(:)'//nl// &
        'integer,intent(in) :: code'//nl//'integer :: j,k'//nl//'j=1'//nl//'k=2'//nl// &
        'rows(j)%code=code'//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use demo_types,only: row_t,manage'//nl//'implicit none'//nl// &
        'type(row_t),allocatable :: data(:),other(:)'//nl// &
        'allocate(data(2),other(2))'//nl//'call manage(rows=data,code=(data(1)%code))'//nl//'end program'
    ! The same case with an independent bare companion permits testing source
    ! grouping rather than being rejected by the earlier semantic alias fence.
    character(*),parameter :: independent='code=(data(1)%code)'
    character(*),parameter :: alternate='code=other(1)%code'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    character(:),allocatable :: src
    integer :: trial,pc,store,actual,scalar,which,other,j,k
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'initial parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'initial independent producer')
    call locate()
    do trial=1,5
        bad=p
        select case(trial)
        case(1)
            bad%expressions(actual)%symbol=other
        case(2)
            bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(3)
            bad%expressions(bad%code(store)%b)%symbol=k
        case(4)
            bad%symbols(which)%dummy_intent=2
        case(5)
            bad%expressions(actual)%parenthesized=.true.
        end select
        select case(trial)
        case(1,2)
            call expect(valid_intrinsic_owning_inout_actual(bad,actual,which,0),'mutated actual still structurally valid')
        case(3)
            call expect(valid_intrinsic_owning_inout_field_store(bad,bad%code(store)),'alternate selector still structurally valid')
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer must reject substituted owned binding, selector, occurrence, intent or parentheses')
    end do
    trial=6
    j=index(source,independent)
    call expect(j>1,'companion source in fixture')
    src=source(:j-1)//alternate//source(j+len(independent):)
    call parse_subset(src,p,d)
    call expect(d%code==0,'independent companion parser')
    call verify_frontend(src,p,d)
    call expect(d%code==0,'independent companion producer')
    call locate()
    bad=p
    bad%expressions(scalar)%parenthesized=.true.
    call expect(.not.flat_record_matrix_out_actual_conflict(bad,bad%code(pc)%symbol,bad%code(pc)%items), &
        'different root arrays do not hit semantic alias fence')
    d=diagnostic_t()
    call verify_frontend(src,bad,d)
    call expect(d%code/=0,'producer must reject forged detached companion grouping')
    print '(a)','PASS: six owning vector INOUT source binding, selector, and grouping mutations'
contains
    subroutine locate()
        integer :: n
        pc=0;store=0;which=0;other=0;k=0
        do n=1,p%nc
            if(p%code(n)%op==op_call)pc=n
            if(valid_intrinsic_owning_inout_field_store(p,p%code(n)))store=n
        end do
        call expect(min(pc,store)>0,'actual CALL and owned scalar field store')
        actual=p%code(pc)%items(1)
        scalar=p%code(pc)%items(2)
        which=p%procedures(p%code(pc)%symbol)%args(1)
        do n=1,p%ns
            if(trim(p%symbols(n)%name)=='other')other=n
            if(trim(p%symbols(n)%name)=='k')k=n
        end do
        call expect(min(actual,scalar,which,other,k)>0,'actual/formal, alternate owned variable and selector')
    end subroutine
    subroutine expect(ok,reason)
        logical,intent(in) :: ok
        character(*),intent(in) :: reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
