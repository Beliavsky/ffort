! SPDX-License-Identifier: MIT
program test_external_vector_result_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: diag
    type(program_t) :: prog
    integer :: i,j,root,f,r
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface change'//nl//'function vector(x)'//nl//'integer,intent(in)::x(:)'//nl// &
        'integer::vector(size(x))'//nl//'end function'//nl//'end interface'//nl//'end module'//nl// &
        'program example'//nl//'use interfaces,only:change'//nl//'implicit none'//nl//'integer::x(2),y(2)'//nl// &
        'x=[4,9]'//nl//'y=change(x)'//nl//'if(any(y/=[8,18])) error stop'//nl//'end program'//nl// &
        'function vector(x)'//nl//'implicit none'//nl//'integer,intent(in)::x(:)'//nl// &
        'integer::vector(size(x))'//nl//'vector=2*x'//nl//'end function'
    do i=0,6
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse direct vector call')
        root=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_user_call)root=j
        end do
        call expect(root>0,'find vector root')
        f=prog%expressions(root)%symbol
        r=prog%procedures(f)%result_symbol
        select case(i)
        case(1)
            prog%module_external_interfaces(1)%extent_words(1,1,module_external_result_slot)=2
        case(2)
            prog%symbols(r)%lower_bound=0
        case(3)
            prog%expressions(root)%rank=0
        case(4)
            prog%expressions(root)%extent=2
        case(5)
            prog%expressions(root)%generic_id=0
        case(6)
            prog%symbols(prog%procedures(f)%args(1))%dummy_intent=3
        end select
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source verifier')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime proof of descriptor result and invocation')
    end do
    print *, 'PASS: external vector result with six forged proofs rejected'
contains
    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *, i, ': ', label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
