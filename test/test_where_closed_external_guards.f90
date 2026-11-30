! SPDX-License-Identifier: MIT
program test_where_closed_external_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,r,f,k,s
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface calculate'//nl//'function vector(x)'//nl//'real,intent(in)::x(:)'//nl// &
        'real::vector(size(x))'//nl//'end function'//nl//'end interface'//nl//'end module'//nl// &
        'program witness'//nl//'use interfaces,only:calculate'//nl//'implicit none'//nl// &
        'real::x(2),y(2)'//nl//'x=[2.0,4.0]'//nl//'y=0.0'//nl// &
        'where(x>2.0) y=calculate(x)'//nl//'if(any(y/=[0.0,8.0])) error stop'//nl//'end program'//nl// &
        'function vector(x)'//nl//'implicit none'//nl//'real,intent(in)::x(:)'//nl// &
        'real::vector(size(x)),temp(size(x))'//nl//'temp=2.0*x'//nl//'vector=temp'//nl//'end function'
    do i=0,4
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse checked WHERE')
        r=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_user_call)r=j
        end do
        call expect(r/=0,'find call')
        f=prog%expressions(r)%symbol
        k=prog%procedures(f)%first
        s=prog%code(k)%symbol
        select case(i)
        case(1)
            prog%code(k)%op=op_print
        case(2)
            prog%symbols(s)%is_saved=.true.
        case(3)
            prog%code(k)%symbol=prog%procedures(f)%args(1)
        case(4)
            prog%code(k)%op=op_random_number
        end select
        call expect(valid_where_external_math(prog,prog%expressions(r)).eqv.(i==0),'closed body effect')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'source and closed effect verifier')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime closed effect')
    end do
    print *, 'PASS: four forged WHERE function effects'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *,i,': ',label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
