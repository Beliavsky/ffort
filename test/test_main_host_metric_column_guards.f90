! SPDX-License-Identifier: MIT
program test_main_host_metric_column_guards
    use, intrinsic :: iso_fortran_env, only: error_unit, int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source= &
        'module m'//nl//'implicit none'//nl//'contains'//nl// &
        'real(8) function value(x)'//nl//'real(8), intent(in):: x(:)'//nl// &
        'value=sum(x)'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:value'//nl//'implicit none'//nl//&
        'real(8), allocatable :: a(:,:), b(:,:)'//nl//'real(8), allocatable,target :: dest(:,:)'//nl// &
        'integer :: i,j'//nl//'i=0'//nl//'j=4'//nl// &
        'allocate(a(-2:0,3:6),b(-2:0,3:6),dest(1,3:6))'//nl//'a=7.0_8'//nl//'b=8.0_8'//nl//'dest=9.0_8'//nl// &
        'call fill()'//nl//'if(dest(1,4)/=7.0_8.or.dest(1,5)/=9.0_8)error stop 1'//nl// &
        'contains'//nl//'subroutine fill()'//nl//'dest(:,j)=[value(a(i:,j))]'//nl// &
        'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: diag
    integer :: k,pc,b,j,c,r,trial,n,roots(max_main_host_metric_reads)

    trial=0
    call parse_subset(source,p,diag)
    call require(diag%code==0,'source parse')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'source verification')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'private snapshot feeds selected live column')
    pc=0;b=0;j=0
    do k=1,p%nc
        if(main_host_metric_column_reads(p,p%code(k),roots,n))then
            pc=k;r=roots(1)
        end if
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='b')b=k
        if(p%symbols(k)%name=='j')j=k
    end do
    call require(min(pc,b,j,r)>0,'found exact suffix selector source roles')
    c=p%expressions(r)%left

    trial=1
    bad=p;bad%expressions(r)%symbol=b
    call require(main_host_metric_column_reads(bad,bad%code(pc),roots,n),'alternate actual structurally eligible')
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'same-schema source swap independently rejected')

    do trial=2,5
        bad=p
        select case(trial)
        case(2)
            bad%expressions(r)%right=c
        case(3)
            bad%expressions(r)%left2=r
        case(4)
            bad%symbols(bad%procedures(1)%args(1))%dummy_intent=3
        case(5)
            bad%code(bad%procedures(1)%first)%op=op_print
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native validation rejects unproved metric expression or effect')
    end do
    print '(a)','PASS: 5 source and native MAIN metric column guards'
contains
    subroutine require(ok,what)
        logical,intent(in) :: ok
        character(*),intent(in) :: what
        if(ok)return
        write(error_unit,'(i0,2a)') trial,': ',what
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
