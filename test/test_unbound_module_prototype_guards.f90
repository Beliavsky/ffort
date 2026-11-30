! SPDX-License-Identifier: MIT
program test_unbound_module_prototype_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'module api'//nl//'interface'//nl//'subroutine solve(a,fun)'//nl// &
        'real, dimension(:,:), intent(inout) :: a'//nl//'interface'//nl//'function fun(x)'//nl// &
        'real, dimension(:), intent(in) :: x'//nl//'real :: fun'//nl//'end function'//nl// &
        'end interface'//nl//'end subroutine'//nl//'end interface'//nl//'end module'//nl// &
        'program demo'//nl//'use api, only: solve'//nl//'implicit none'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: trial

    trial=0
    call parse_subset(src,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(src,good,diag)
    call expect(diag%code==0,'adapter')
    call execute_program(good,diag,max_steps=10000_int64)
    call expect(diag%code==0,'execute')
    call expect(allocated(good%module_external_interfaces),'prototype table')
    call expect(size(good%module_external_interfaces)==1,'one declaration')
    do trial=1,6
        bad=good
        associate(slot=>bad%module_external_interfaces(1))
        select case(trial)
        case(1); slot%target=1
        case(2); slot%callbacks(1)%argument=3
        case(3); slot%callbacks(1)%kinds(1)=16
        case(4); slot%ranks(1)=4
        case(5); slot%types(2)=ty_real
        case(6); slot%callbacks(1)%names(1)='altered'
        end select
        end associate
        diag=diagnostic_t()
        call verify_frontend(src,bad,diag)
        call expect(diag%code/=0,'adapter rejected forged prototype')
        if(trial==6)cycle ! A valid alternative name is a source mismatch, not invalid standalone IR.
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'runtime rejected forged prototype')
    end do
    print '(a)','PASS unbound prototype source and runtime guards'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program test_unbound_module_prototype_guards
