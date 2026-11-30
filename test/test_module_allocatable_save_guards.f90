! SPDX-License-Identifier: MIT
program test_module_allocatable_save_guards
    use, intrinsic :: iso_fortran_env, only: int64, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::explicit_save='real(8),allocatable,save'
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'private'//nl// &
        'public:: x, set, advance, clear'//nl//explicit_save//' :: x(:)'//nl// &
        'real(4),allocatable,save :: private_x(:)'//nl//'contains'//nl// &
        'subroutine set()'//nl//'allocate(x(-2:0))'//nl//'x=[1.0_8,2.0_8,3.0_8]'//nl// &
        'allocate(private_x(0))'//nl//'end subroutine'//nl// &
        'subroutine advance(r)'//nl//'real(8), intent(out) :: r'//nl//'r=fold(x)'//nl// &
        'x=x+1.0_8'//nl//'if(.not.allocated(private_x).or.size(private_x)/=0)error stop 1'//nl// &
        'end subroutine'//nl// &
        'real(8) function fold(a)'//nl//'real(8),intent(in) :: a(:)'//nl//'fold=sum(a)'//nl// &
        'end function'//nl// &
        'subroutine clear()'//nl//'deallocate(private_x)'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use m, only: x, set, advance, clear'//nl//'implicit none'//nl// &
        'real(8)::r'//nl//'if(allocated(x))error stop 2'//nl//'call set()'//nl// &
        'call advance(r)'//nl//'if(r/=6.0_8.or.lbound(x,1)/=-2)error stop 3'//nl// &
        'call advance(r)'//nl//'if(r/=9.0_8.or.x(-2)/=3.0_8)error stop 4'//nl// &
        'deallocate(x)'//nl//'if(allocated(x))error stop 5'//nl//'call clear()'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,s
    trial=0;s=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse explicit SAVE as a regular module descriptor')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent source attestation')
    do k=1,p%ns
        if(p%symbols(k)%name=='x'.and.p%symbols(k)%scope<0)s=k
    end do
    call expect(s>0,'module vector symbol')
    call expect(valid_module_allocatable_real_vector(p,s),'valid rank-one module vector')
    call expect(.not.p%symbols(s)%is_saved,'no synthetic procedure-local SAVE marker')
    do k=1,2
        call execute_program(p,d,max_steps=50000_int64)
        call expect(d%code==0,'module values persist in calls but reset between interpreter invocations')
    end do
    do trial=1,10
        bad=p
        select case(trial)
        case(1);bad%symbols(s)%rank=2
        case(2);bad%symbols(s)%is_target=.true.
        case(3);bad%symbols(s)%is_pointer=.true.
        case(4);bad%symbols(s)%is_saved=.true.
        case(5);bad%symbols(s)%parameter_ready=.true.
        case(6);bad%symbols(s)%constant_value=value_t(tag=ty_real,r=1.0)
        case(7);bad%symbols(s)%initializer_expr=bad%symbols(s)%kind_expr
        case(8);bad%symbols(s)%upper_bound=1_int64
        case(9);bad%symbols(s)%kind_expr=p%ne+1
        case(10);bad%symbols(s)%scope=0
        end select
        call expect(.not.valid_module_allocatable_real_vector(bad,s),'reject malformed descriptor or owner')
        if(trial/=9.and.trial/=10)then
            d=diagnostic_t()
            call verify_frontend(source,bad,d)
            call expect(d%code/=0,'independent source verifier rejects altered declaration metadata')
        end if
    end do
    print '(a)','PASS: explicit module SAVE persistence, independent invocations and ten declaration guards'
contains
    subroutine expect(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
