! SPDX-License-Identifier: MIT
program test_contextual_error_name_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program p'//nl//'implicit none'//nl// &
        'real :: other, &'//nl//'   error'//nl// &
        'other=1.0'//nl//'error=other+2.0'//nl//'if(error>0.0) error=error+1.0'//nl// &
        'if(error<0.0) error stop (19)'//nl//'print "(f4.1)",error'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,pc,stop_pc,err,other,out,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'independent parser accepts exact fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer accepts contextual declaration and uses')
    err=0;other=0;pc=0;stop_pc=0;out=0
    do j=1,p%ns
        if(trim(p%symbols(j)%name)=='error')err=j
        if(trim(p%symbols(j)%name)=='other')other=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_error_stop)stop_pc=j
        if(p%code(j)%op==op_print)out=p%code(j)%items(1)
        if(p%code(j)%op==op_assign.and.p%code(j)%symbol==err)pc=j
    end do
    call expect(min(err,other,out,pc,stop_pc)>0,'two grouped bindings, logical assignment, output and actual ERROR STOP')
    do trial=1,6
        bad=p
        select case(trial)
        case(1)
            bad%code(pc)%column=bad%code(pc)%column+1
        case(2)
            bad%code(pc)%symbol=other
        case(3)
            bad%expressions(out)%symbol=other
        case(4)
            bad%code(stop_pc)%op=op_assign
            bad%code(stop_pc)%symbol=err
        case(5)
            bad%symbols(err)%is_target=.true.
        case(6)
            bad%code(pc)%op=op_error_stop
            bad%code(pc)%symbol=0
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged source occurrence, binding, attribute or grammar role')
    end do
    print '(a)','PASS: six contextual ERROR name source occurrence, binding and grammar-role mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in) :: ok
        character(*),intent(in) :: reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine expect
end program
