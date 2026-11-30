! SPDX-License-Identifier: MIT
program test_uninitialized_saved_array_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: diag
    type(program_t) :: p
    integer :: i, j, slot, source_pc
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program main'//nl//'implicit none'//nl// &
        'integer :: x'//nl//'call hold(3,x)'//nl//'if(x/=3) error stop'//nl// &
        'call hold(0,x)'//nl//'if(x/=3) error stop'//nl//'end program'//nl// &
        'subroutine hold(n,m)'//nl//'implicit none'//nl//'integer,intent(in)::n'//nl// &
        'integer,intent(out)::m'//nl//'integer,save::cells(2:3,4:5)'//nl// &
        'if(n/=0)cells(3,5)=n'//nl//'m=cells(3,5)'//nl//'end subroutine'
    do i=0,8
        call parse_subset(source,p,diag)
        call expect(diag%code==0,'parse SAVE matrix')
        slot=0;source_pc=0
        do j=1,p%ns
            if(p%symbols(j)%name=='cells')slot=j
        end do
        call expect(slot>0,'saved matrix symbol')
        do j=1,p%nc
            if(p%code(j)%op==op_assign.and.p%code(j)%symbol==slot)source_pc=j
        end do
        call expect(source_pc>0,'saved matrix write')
        select case(i)
        case(1); p%symbols(slot)%is_pointer=.true.
        case(2); p%symbols(slot)%is_target=.true.
        case(3); p%symbols(slot)%is_allocatable=.true.
        case(4); p%symbols(slot)%parameter_ready=.true.
        case(5); allocate(p%symbols(slot)%constant_values(4))
        case(6); p%symbols(slot)%upper_bound2=999
        case(7); p%code(source_pc)%d=0
        case(8); p%code(source_pc)%b=0
        end select
        call verify_frontend(source,p,diag)
        call expect((diag%code==0).eqv.(i==0),'independent declaration or write guard')
        diag=diagnostic_t()
        call execute_program(p,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime ownership and element guards')
    end do
    print *, 'PASS: uninitialized SAVE matrix guards'
contains
    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *, i, ': ', label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
