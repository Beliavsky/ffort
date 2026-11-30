! SPDX-License-Identifier: MIT
program test_module_external_interface_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module kinds'//nl//'integer, parameter :: sp=4'//nl//'end module'//nl// &
        'module interfaces'//nl//'interface'//nl//'subroutine add(x,y)'//nl//'use kinds'//nl// &
        'real(sp), intent(in) :: x'//nl//'real(sp), intent(out) :: y'//nl// &
        'end subroutine'//nl//'end interface'//nl//'end module'//nl// &
        'program p'//nl//'use interfaces, only: add'//nl//'implicit none'//nl//'real :: y'//nl// &
        'call add(3.0,y)'//nl//'if(y/=4.0) error stop 1'//nl//'end program'//nl// &
        'subroutine add(x,y)'//nl//'implicit none'//nl//'real, intent(in) :: x'//nl//'real, intent(out) :: y'//nl// &
        'y=x+1'//nl//'end subroutine'
    type(program_t) :: base,bad
    type(diagnostic_t) :: d
    integer :: trial

    trial=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'source parses')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'source verifies')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'source executes')
    call expect(size(base%module_external_interfaces)==1,'one interface')
    call expect(module_external_main_import(base,'add')==1,'one bare MAIN import')
    do trial=1,12
        bad=base
        associate(a=>bad%module_external_interfaces(1))
            select case(trial)
            case(1); a%target=0
            case(2); a%kinds(1)=8
            case(3); a%intents(1)=2
            case(4); a%names(2)='x'
            case(5); a%kind_symbols(1)=0
            case(6); a%n=0
            case(7); a%dependency=2
            case(8); bad%module_private(2)=.true.
            case(9); a%column=a%column+1
            case(10); a%line=a%line+1
            case(11); a%is_function=.true.
            case(12); a%types(module_external_result_slot)=ty_real
            end select
        end associate
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source guard')
        if(trial==9.or.trial==10)cycle
        call expect(.not.valid_module_external_interfaces(bad),'runtime proof')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code/=0,'runtime rejects before external call')
    end do
    trial=13
    bad=base
    bad%ng=1
    if(allocated(bad%generics))deallocate(bad%generics)
    call expect(.not.valid_module_external_interfaces(bad),'unallocated generic table guard')
    print '(a)','PASS: module interface source proof and 10 shared metadata guards'

contains

    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine expect
end program test_module_external_interface_guards
