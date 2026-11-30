! SPDX-License-Identifier: MIT
program test_nested_external_generic_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,u,callsite,caller
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface choose'//nl//'function inner(x)'//nl//'integer,intent(in)::x'//nl//'integer::inner'//nl// &
        'end function'//nl//'function inner_r(x)'//nl//'real,intent(in)::x'//nl//'real::inner_r'//nl// &
        'end function'//nl//'end interface'//nl//'interface'//nl//'function outer(x)'//nl// &
        'integer,intent(in)::x'//nl//'integer::outer'//nl//'end function'//nl//'end interface'//nl//'end module'//nl// &
        'program witness'//nl//'use interfaces,only:outer'//nl//'implicit none'//nl// &
        'if(outer(4)/=9) error stop'//nl//'end program'//nl// &
        'function outer(x)'//nl//'use interfaces,only:choose'//nl//'implicit none'//nl// &
        'integer,intent(in)::x'//nl//'integer::outer'//nl//'outer=choose(x=x)+1'//nl//'end function'//nl// &
        'function inner(x)'//nl//'implicit none'//nl//'integer,intent(in)::x'//nl//'integer::inner'//nl// &
        'inner=2*x'//nl//'end function'//nl//'function inner_r(x)'//nl//'implicit none'//nl// &
        'real,intent(in)::x'//nl//'real::inner_r'//nl//'inner_r=2*x'//nl//'end function'
    do i=0,4
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse original')
        callsite=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind/=ex_user_call.or.prog%expressions(j)%scope==0)cycle
            callsite=j
        end do
        call expect(callsite/=0,'find nested call')
        caller=prog%expressions(callsite)%scope
        u=0
        do j=1,prog%nu
            if(prog%use_scopes(j)==caller)u=j
        end do
        call expect(u/=0,'find local USE')
        select case(i)
        case(1)
            prog%use_scopes(u)=0
        case(2)
            prog%only_names(1,u)='unused'
        case(3)
            prog%expressions(callsite)%scope=0
        case(4)
            prog%procedures(caller)%is_recursive=.true.
        end select
        call expect(valid_typed_external_function_call(prog,prog%expressions(callsite)).eqv.(i==0),'local binding proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source proof')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime nested call proof')
    end do
    print *, 'PASS: exact call-site USE and four forged nesting cases'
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
