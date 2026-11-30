! SPDX-License-Identifier: MIT
program test_main_host_matrix_column_guards
    use, intrinsic :: iso_fortran_env, only: error_unit, int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source= &
        'program p'//nl//'implicit none'//nl// &
        'real(8), allocatable,target :: a(:,:)'//nl//'integer :: i,j'//nl// &
        'allocate(a(-2:0,3:6))'//nl//'a=7.0_8'//nl//'i=4'//nl//'j=5'//nl// &
        'call fill()'//nl//'if(any(a(:,4)/=[1.0_8,2.0_8,3.0_8]))error stop 1'//nl// &
        'if(any(a(:,3)/=7.0_8).or.any(a(:,5:6)/=7.0_8))error stop 2'//nl// &
        'contains'//nl//'subroutine fill()'//nl//'a(:,i)=[1.0_8,2.0_8,3.0_8]'//nl// &
        'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: diag
    integer :: k,pc,j,c,r,trial

    trial=0
    call parse_subset(source,p,diag)
    call require(diag%code==0,'source parse')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'source verification')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'only selected live column receives values')
    pc=0;j=0
    do k=1,p%nc
        if(valid_main_host_matrix_store(p,p%code(k)))pc=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='j')j=k
    end do
    call require(min(pc,j)>0,'found exact captured column instruction')
    c=p%code(pc)%c;r=p%expressions(c)%left2
    call require(min(c,r)>0,'found source-bound target and selector')

    trial=1
    bad=p;bad%expressions(r)%symbol=j
    call require(valid_main_host_matrix_store(bad,bad%code(pc)),'alternate column variable is mechanically eligible')
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'wrong lexical column expression independently rejected')

    do trial=2,5
        bad=p
        select case(trial)
        case(2)
            bad%expressions(c)%triplet=[.false.,.true.,.false.]
        case(3)
            bad%expressions(c)%right=r
        case(4)
            bad%expressions(c)%left2=c
        case(5)
            bad%expressions(c)%rank=2
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native validation rejects unproved column metadata')
    end do
    print '(a)','PASS: 5 source and native MAIN matrix column guards'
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
