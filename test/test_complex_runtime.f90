! SPDX-License-Identifier: MIT
program test_complex_runtime
    use, intrinsic :: iso_fortran_env, only: int64, real64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program p'//nl//'implicit none'//nl// &
        'complex(kind=8)::z,w,q'//nl//'real(kind=8)::x'//nl// &
        'x=huge(1.0_8)'//nl//'z=cmplx(x,0.0_8,kind=8)'//nl// &
        'w=cmplx(0.75_8,0.75_8,kind=8)'//nl//'q=z/w'//nl// &
        'if(abs(real(q,8)/x-2.0_8/3.0_8)>1.e-14_8)error stop 1'//nl// &
        'if(abs(aimag(q)/x+2.0_8/3.0_8)>1.e-14_8)error stop 2'//nl// &
        'z=cmplx(3.0_8,4.0_8,kind=8)'//nl//'if(abs(z)/=5.0_8)error stop 3'//nl// &
        'if(int(z)/=3)error stop 4'//nl// &
        'if(abs(conjg(z)-cmplx(3.0_8,-4.0_8,kind=8))>1.e-14_8)error stop 5'//nl// &
        'end program'
    integer :: which,e,j,checks
    checks=0
    do which=0,6
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse baseline')
        e=0
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='cmplx')then
                e=j;exit
            end if
        end do
        call expect(e>0,'find CMPLX')
        select case(which)
        case(1);p%expressions(e)%intrinsic_mask=0
        case(2);p%expressions(e)%typ=ty_real
        case(3);p%expressions(e)%real_kind=4
        case(4);p%expressions(e)%rank=1
        case(5);p%expressions(e)%args(1)=e
        case(6)
            j=p%expressions(e)%args(2)
            p%expressions(j)%value%c=cmplx(1.0_real64,0.0_real64,real64)
        end select
        call execute_program(p,d,max_steps=100000_int64)
        call expect((d%code==0).eqv.(which==0),'runtime admission')
        if(which>0)call expect(d%code==2,'runtime diagnostic code')
    end do
    print '(a,i0,a)','PASS ',checks,' complex runtime checks'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,which,label,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end subroutine
end program
