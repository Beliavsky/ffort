! SPDX-License-Identifier: MIT
program test_main_host_matrix_store_guards
    use, intrinsic :: iso_fortran_env, only: error_unit, int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source= &
        'program p'//nl//'implicit none'//nl// &
        'real(8), allocatable,target :: a(:,:),b(:,:)'//nl// &
        'allocate(a(-2:0,3:6),b(-2:0,3:6))'//nl//'a=7.0_8'//nl//'b=8.0_8'//nl// &
        'call fill()'//nl//'if(any(a/=2.0_8).or.any(b/=8.0_8))error stop 1'//nl// &
        'contains'//nl//'subroutine fill()'//nl//'a=2.0_8'//nl//'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: diag
    integer :: j,pc,s,b,trial

    trial=0
    call parse_subset(source,p,diag)
    call require(diag%code==0,'source parse')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'source verification')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'exact owner receives store, canary unchanged')
    pc=0;b=0
    do j=1,p%nc
        if(valid_main_host_matrix_store(p,p%code(j)))pc=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='b')b=j
    end do
    call require(min(pc,b)>0,'found proofed store and alternate matrix')
    s=p%code(pc)%symbol
    call require(.not.host_symbol_visible(p,s,p%code(pc)%scope),'store does not expand generic visibility')

    trial=1
    bad=p;bad%code(pc)%symbol=b
    call require(valid_main_host_matrix_store(bad,bad%code(pc)),'alternate owner mechanically eligible')
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'different same-schema lexical target rejected by independent frontend')

    do trial=2,7
        bad=p
        select case(trial)
        case(2)
            bad%symbols(s)%is_target=.false.
        case(3)
            bad%expressions(bad%code(pc)%a)%rank=2
        case(4)
            bad%code(pc)%b=bad%code(pc)%a
        case(5)
            bad%code(pc)%statement_label=10
        case(6)
            bad%code(pc)%symbol=bad%ns+1
        case(7)
            bad%procedures(bad%code(pc)%scope)%is_recursive=.true.
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native validation rejects unproved store')
    end do
    print '(a)','PASS: 7 source and native MAIN matrix store guards'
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
