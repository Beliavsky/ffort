! SPDX-License-Identifier: MIT
program test_standalone_module_constants_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'module fixed_values'//nl//'integer, parameter :: ik=selected_int_kind(9)'//nl// &
        'real, parameter :: factor=0.25'//nl//'end module'//nl// &
        'program p'//nl//'implicit none'//nl//'real :: q'//nl//'call rescale(8.0,q)'//nl// &
        'if(q/=2.0) error stop 1'//nl//'end program'//nl// &
        'subroutine rescale(x,y)'//nl//'use fixed_values'//nl//'implicit none'//nl// &
        'real, intent(in) :: x'//nl//'real, intent(out) :: y'//nl//'y=x*factor'//nl//'end subroutine'
    type(program_t) :: good, bad
    type(diagnostic_t) :: d
    integer :: k, f, u, trial

    trial=0
    call parse_subset(src,good,d)
    call expect(d%code==0,'standalone bare use parses')
    call verify_frontend(src,good,d)
    call expect(d%code==0,'standalone bare use verifies')
    call execute_program(good,d,max_steps=10000_int64)
    call expect(d%code==0,'standalone bare use executes')
    f=1;u=1
    k=procedure_use_symbol(good,f,'factor')
    call expect(k>0,'positive scoped constant binding')
    do trial=1,6
        bad=good
        select case(trial)
        case(1); bad%symbols(k)%is_parameter=.false.
        case(2); bad%symbols(k)%constant_value%tag=ty_integer
        case(3); bad%symbols(k)%initializer_expr=0
        case(4); bad%use_lines(u)=bad%procedures(f)%line
        case(5); bad%n_only(u)=1
        case(6); bad%uses(u)=0
        end select
        call expect(.not.valid_use_renames(bad),'native import preflight rejected')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code/=0,'native execution rejected before use')
    end do
    print '(a)','PASS: six standalone module constant preflight cases'
contains
    subroutine expect(ok,message)
        logical,intent(in) :: ok
        character(*),intent(in) :: message
        if(ok)return
        print *,trial,message
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
