! SPDX-License-Identifier: MIT
program test_computed_external_vector_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,j,r,x,d,f
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface twice'//nl//'function dup(x)'//nl//'integer,intent(in)::x(:)'//nl// &
        'integer::dup(size(x))'//nl//'end function'//nl//'end interface'//nl//'end module'//nl// &
        'program witness'//nl//'use interfaces,only:twice'//nl//'implicit none'//nl// &
        'integer::a(2),b(2)'//nl//'a=[2,4]'//nl//'b=twice(a+1)'//nl// &
        'if(any(b/=[6,10])) error stop'//nl//'end program'//nl// &
        'function dup(x)'//nl//'implicit none'//nl//'integer,intent(in)::x(:)'//nl// &
        'integer::dup(size(x))'//nl//'dup=2*x'//nl//'end function'
    do i=0,5
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse computed external input')
        r=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_user_call)r=j
        end do
        call expect(r/=0,'find invocation')
        x=prog%expressions(r)%args(1)
        f=prog%expressions(r)%symbol
        d=prog%procedures(f)%args(1)
        select case(i)
        case(1)
            prog%symbols(d)%dummy_intent=3
        case(2)
            prog%expressions(x)%right=x
        case(3)
            prog%expressions(x)%kind=ex_user_call
            prog%expressions(x)%symbol=f
            prog%expressions(x)%args=[prog%expressions(x)%left]
        case(4)
            prog%expressions(prog%expressions(x)%right)%scope=f
        case(5)
            prog%expressions(x)%op='invalid'
        end select
        call expect(valid_typed_external_function_call(prog,prog%expressions(r)).eqv.(i==0),'bounded actual proof')
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source verifier')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime no-writeback proof')
    end do
    print *, 'PASS: computed external vector and five malformed actual proofs'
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
