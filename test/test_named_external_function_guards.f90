! SPDX-License-Identifier: MIT
program test_named_external_function_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: diag
    type(program_t) :: prog
    integer :: i,j,root,g,head,actual
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module interfaces'//nl//'implicit none'//nl// &
        'interface pick'//nl//'function specific_i(x)'//nl//'integer,intent(in)::x'//nl// &
        'integer::specific_i'//nl//'end function'//nl//'function specific_r(x)'//nl// &
        'real,intent(in)::x'//nl//'real::specific_r'//nl//'end function'//nl//'end interface'//nl//'end module'//nl// &
        'program example'//nl//'use interfaces,only:pick'//nl//'implicit none'//nl//'integer::x'//nl// &
        'x=pick(x=42)'//nl//'if(x/=42) error stop'//nl//'end program'//nl// &
        'function specific_i(x)'//nl//'implicit none'//nl//'integer,intent(in)::x'//nl// &
        'integer::specific_i'//nl//'specific_i=x'//nl//'end function'//nl// &
        'function specific_r(x)'//nl//'implicit none'//nl//'real,intent(in)::x'//nl// &
        'real::specific_r'//nl//'specific_r=x'//nl//'end function'
    do i=0,9
        call parse_subset(source,prog,diag)
        call expect(diag%code==0,'parse named external function')
        root=0
        do j=1,prog%ne
            if(prog%expressions(j)%kind==ex_user_call)root=j
        end do
        call expect(root>0,'find function call')
        g=prog%expressions(root)%generic_id
        call expect(g==1,'find generic')
        head=prog%generics(g)%external_group
        call expect(head==1,'find full interface')
        actual=prog%expressions(root)%args(1)
        select case(i)
        case(1)
            prog%generics(g)%nprocedures=1
            prog%generics(g)%procedure_names(2)=''
            prog%generics(g)%procedures(2)=0
        case(2)
            prog%module_external_interfaces(head+1)%target=0
        case(3)
            prog%module_external_interfaces(head+1)%is_function=.false.
        case(4)
            prog%expressions(root)%symbol=prog%generics(g)%procedures(2)
        case(5)
            prog%expressions(root)%real_kind=8
        case(6)
            prog%only_names(1,1)='not_imported'
        case(7)
            prog%expressions(root)%generic_id=0
        case(8)
            prog%expressions(root)%generic_id=prog%ng+1
        case(9)
            prog%expressions(actual)%real_kind=8
        end select
        call verify_frontend(source,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source verifier')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime function and overload proof')
    end do
    print *, 'PASS: named external function guard mutations'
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
