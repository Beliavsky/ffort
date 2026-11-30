program test_complex_parser
    use, intrinsic :: iso_fortran_env, only: real64
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(*), parameter :: nl=new_line('a')
    integer :: checks=0, j, found
    call accepted('complex :: result'//nl//'result=(1.,2.)','contextual RESULT name')
    call accepted('complex :: z'//nl//'z=(1.0,-2.0)', 'signed literal')
    found=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_literal.or.p%expressions(j)%typ/=ty_complex)cycle
        found=found+1
        call expect(p%expressions(j)%left>0.and.p%expressions(j)%right>0,'literal components retained')
        call expect(p%expressions(j)%value%c==cmplx(1.0_real64,-2.0_real64,real64),'literal cache')
        call expect(p%expressions(j)%real_kind==4,'default literal kind')
    end do
    call expect(found==1,'complex literal present')
    call accepted('integer(kind=8),parameter::i=1'//nl//'real(kind=8),parameter::r=2.0_8'//nl// &
        'complex(kind=8)::z'//nl//'z=(i,r)','named literal components')
    call accepted('complex::z'//nl//'z=(1_8,2_8)','integer components do not widen')
    do j=1,p%ne
        if(p%expressions(j)%typ==ty_complex.and.p%expressions(j)%kind==ex_literal) &
            call expect(p%expressions(j)%real_kind==4,'integer component kind ignored')
    end do
    call mask_case('cmplx(1)',1,4)
    call mask_case('cmplx(1,2)',3,4)
    call mask_case('cmplx(1,2,8)',7,8)
    call mask_case('cmplx(x=1,kind=8)',5,8)
    call mask_case('cmplx(kind=8,y=2,x=1)',7,8)
    call accepted('complex::z'//nl//'real(kind=8)::r'//nl//'z=(1.,2.)'//nl//'r=real(z,8)','explicit conversion')
    call accepted('complex::z'//nl//'complex(kind=8)::w'//nl//'z=(1.,2.)'//nl//'w=z+1.0_8', &
        'mixed real kind promotion')
    found=0
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_binary.and.p%expressions(j)%op=='+')then
            found=found+1
            call expect(p%expressions(j)%typ==ty_complex.and.p%expressions(j)%real_kind==8,'promotion metadata')
        end if
    end do
    call expect(found==1,'promotion present')
    call accepted('complex(kind=8)::z'//nl//'real(kind=8)::r'//nl//'z=(1.0_8,2.0_8)'//nl// &
        'r=real(z)+aimag(z)+abs(z)','complex real-valued functions')
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_call)cycle
        if(p%expressions(j)%op=='real'.or.p%expressions(j)%op=='aimag'.or.p%expressions(j)%op=='abs') &
            call expect(p%expressions(j)%typ==ty_real.and.p%expressions(j)%real_kind==8,'real-valued kind')
    end do
    call rejected('complex(kind=16)::z','unsupported kind')
    call rejected('complex::z'//nl//'z=cmplx(1,kind=16)','unsupported CMPLX kind')
    call rejected('complex::z'//nl//'z=cmplx((1.,2.),3.)','complex X with Y')
    call rejected('complex::z'//nl//'z=cmplx(1.,(2.,3.))','complex Y')
    call rejected('complex::z'//nl//'z=cmplx(x=1,x=2)','duplicate argument')
    call rejected('complex::z'//nl//'z=cmplx(y=2)','missing X')
    call rejected('complex::z'//nl//'z=cmplx(x=1,2)','positional after keyword')
    call rejected('complex::z'//nl//'integer::k'//nl//'k=4'//nl//'z=cmplx(1,kind=k)','nonconstant kind')
    call rejected('complex::z'//nl//'real::x'//nl//'x=1'//nl//'z=(x,2.)','nonconstant literal component')
    call rejected('complex::z'//nl//'z=(1+2,3)','expression component')
    call rejected('real,parameter::r=1.0'//nl//'complex::z'//nl//'z=(-r,r)','signed named component')
    call rejected('complex::z'//nl//'z=(.true.,2)','logical component')
    call rejected('complex::z'//nl//'logical::ok'//nl//'ok=z<z','ordered comparison')
    call rejected('complex::z'//nl//'z=mod(z,z)','MOD complex')
    call rejected('complex::z'//nl//'z=max(z,z)','MAX complex')
    call rejected('complex::z'//nl//'z=log10(z)','LOG10 complex')
    call rejected('complex::z'//nl//'z=atan(z,z)','two-argument complex ATAN')
    call rejected('real::r'//nl//'r=aimag(r)','AIMAG real')
    print '(a,i0,a)','PASS ',checks,' complex parser checks'
contains
    subroutine accepted(body,label)
        character(*),intent(in)::body,label
        call parse_subset('program p'//nl//'implicit none'//nl//body//nl//'end program',p,d)
        call expect(d%code==0,label)
    end subroutine
    subroutine rejected(body,label)
        character(*),intent(in)::body,label
        call parse_subset('program p'//nl//'implicit none'//nl//body//nl//'end program',p,d)
        call expect(d%code/=0,label)
    end subroutine
    subroutine mask_case(text,mask,kind)
        character(*),intent(in)::text
        integer,intent(in)::mask,kind
        integer::q,n
        call accepted('complex(kind=8)::z'//nl//'z='//text,text)
        n=0
        do q=1,p%ne
            if(p%expressions(q)%kind/=ex_call.or.p%expressions(q)%op/='cmplx')cycle
            n=n+1
            call expect(p%expressions(q)%intrinsic_mask==mask,'CMPLX mask')
            call expect(p%expressions(q)%real_kind==kind,'CMPLX result kind')
        end do
        call expect(n==1,'CMPLX found')
    end subroutine
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,label
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end subroutine
end program
