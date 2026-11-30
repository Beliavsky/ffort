! SPDX-License-Identifier: MIT
program test_omitted_external_function_out_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,r,f,d,x
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface calculate'//nl//'function scalar(x,y)'//nl//'real,intent(in)::x'//nl// &
        'real,optional,intent(out)::y'//nl//'real::scalar'//nl//'end function'//nl// &
        'end interface'//nl//'end module'//nl//'program witness'//nl//'use interfaces,only:calculate'//nl// &
        'implicit none'//nl//'real::x,z'//nl//'x=3.0'//nl//'z=calculate(x)'//nl//'if(z/=6.0) error stop'//nl// &
        'end program'//nl//'function scalar(x,y)'//nl//'implicit none'//nl//'real,intent(in)::x'//nl// &
        'real,optional,intent(out)::y'//nl//'real::scalar'//nl//'if(present(y))y=4.0'//nl//'scalar=2.0*x'//nl//'end function'
    do i=0,4
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse omitted output')
        r=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_user_call)r=j
        end do
        call expect(r/=0,'find direct call')
        f=prog%expressions(r)%symbol
        d=prog%procedures(f)%args(2)
        x=prog%expressions(r)%args(1)
        select case(i)
        case(1)
            prog%expressions(r)%args(2)=x
        case(2)
            prog%expressions(r)%args(1)=0
        case(3)
            prog%symbols(d)%is_optional=.false.
        case(4)
            prog%module_external_interfaces(1)%attributes(2)=0
        end select
        call expect(valid_typed_external_function_call(prog,prog%expressions(r)).eqv.(i==0),'omitted slot proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'source optional and call association proof')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime absent-only proof')
    end do
    print *, 'PASS: four forged absent-only function output associations'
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
