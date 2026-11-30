! SPDX-License-Identifier: MIT
program test_scale_guards
    use, intrinsic :: iso_fortran_env, only: int64, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_value, ieee_quiet_nan
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'real(8)::x'//nl//'x=scale(1.5_8,2_8)'//nl//'if(x/=6.0_8) error stop 1'//nl// &
        'if(kind(scale(1.25_8,3))/=8) error stop 2'//nl//'end program'
    character(*),parameter :: shadow='module m'//nl//'contains'//nl// &
        'function scale(x,i) result(v)'//nl//'real(8),intent(in)::x'//nl//'integer,intent(in)::i'//nl// &
        'real(8)::v'//nl//'v=x+7*i'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:scale'//nl//'real(8)::z'//nl// &
        'z=scale(2.0_8,3)'//nl//'if(z/=23.0_8) error stop 1'//nl//'end program'
    type(program_t)::base, changed
    type(diagnostic_t)::d
    integer::i,f,k,a,b,passed
    passed=0
    call parse_subset(source,base,d)
    call require(d%code==0,'SCALE parsed')
    call verify_frontend(source,base,d)
    call require(d%code==0,'SCALE source attested')
    call execute_program(base,d)
    call require(d%code==0,'SCALE baseline executed')
    f=0;k=0
    do i=1,base%ne
        if(base%expressions(i)%op/='scale')cycle
        if(f==0)then
            f=i
        else
            k=i
        end if
    end do
    call require(f>0.and.k>0,'located SCALE expressions')
    a=base%expressions(f)%args(1);b=base%expressions(f)%args(2)
    changed=base
    changed%expressions(f)%args=[a]
    call reject_execution('wrong operand count')
    changed=base
    changed%expressions(f)%intrinsic_mask=1
    call reject_execution('unexpected intrinsic slots')
    changed=base
    changed%expressions(f)%real_kind=4
    call reject_execution('result kind differs')
    changed=base
    changed%expressions(a)%extent=1_int64
    call reject_execution('noncanonical scalar extent')
    changed=base
    changed%expressions(b)%value%tag=ty_real
    call reject_execution('forged exponent payload tag')
    changed=base
    changed%expressions(k)%intrinsic_mask=1
    call reject_execution('forged SCALE metadata under KIND')
    changed=base
    changed%expressions(a)%value%r=ieee_value(0.0_real64,ieee_quiet_nan)
    call reject_execution('non-finite SCALE operand')
    call parse_subset(shadow,base,d)
    call require(d%code==0,'shadow function parsed')
    call verify_frontend(shadow,base,d)
    call require(d%code==0,'shadow function source attested')
    call execute_program(base,d)
    call require(d%code==0,'shadow function executed')
    f=0
    do i=1,base%ne
        if(base%expressions(i)%kind==ex_user_call) f=i
    end do
    call require(f>0,'located shadow function call')
    changed=base
    changed%expressions(f)%kind=ex_call
    changed%expressions(f)%op='scale'
    changed%expressions(f)%symbol=0
    call verify_frontend(shadow,changed,d)
    call require(d%code/=0,'source naming user SCALE cannot attest intrinsic IR')
    print '(i0,a)', passed, ' native SCALE/identity assertions passed'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)then
            passed=passed+1
            return
        end if
        print '(a)', 'FAILED: '//what
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
    subroutine reject_execution(what)
        character(*),intent(in)::what
        call execute_program(changed,d)
        call require(d%code/=0,what)
    end subroutine
end program
