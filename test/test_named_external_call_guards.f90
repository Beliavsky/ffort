! SPDX-License-Identifier: MIT
program test_named_external_call_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t) :: diag
    type(program_t) :: prog
    integer :: i, j, pc, g, head
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src='module interfaces'//nl//'implicit none'//nl// &
        'interface dispatch'//nl//'subroutine specific_i(x)'//nl//'integer,intent(out)::x'//nl// &
        'end subroutine'//nl//'subroutine specific_r(x)'//nl//'real,intent(out)::x'//nl// &
        'end subroutine'//nl//'end interface'//nl//'end module'//nl// &
        'program example'//nl//'use interfaces,only:dispatch'//nl//'implicit none'//nl//'integer::x'//nl// &
        'call dispatch(x)'//nl//'if(x/=42) error stop'//nl//'end program'//nl// &
        'subroutine specific_i(x)'//nl//'implicit none'//nl//'integer,intent(out)::x'//nl// &
        'x=42'//nl//'end subroutine'//nl// &
        'subroutine specific_r(x)'//nl//'implicit none'//nl//'real,intent(out)::x'//nl// &
        'x=42.0'//nl//'end subroutine'
    do i=0,8
        call parse_subset(src,prog,diag)
        call expect(diag%code==0,'parse named external')
        pc=0
        do j=1,prog%nc
            if(prog%code(j)%op==op_call)pc=j
        end do
        call expect(pc>0,'find CALL')
        g=prog%code(pc)%generic_id
        call expect(g==1,'find generic')
        head=prog%generics(g)%external_group
        call expect(head==1,'find full interface')
        select case(i)
        case(1)
            prog%generics(g)%nprocedures=1
            prog%generics(g)%procedure_names(2)=''
            prog%generics(g)%procedures(2)=0
        case(2)
            prog%module_external_interfaces(head+1)%target=0
        case(3)
            prog%module_external_interfaces(head+1)%intents(1)=3
        case(4)
            prog%code(pc)%symbol=prog%generics(g)%procedures(2)
        case(5)
            prog%generics(g)%external_group=head+1
        case(6)
            prog%only_names(1,1)='not_imported'
        case(7)
            prog%generics(g)%external_group=0
        case(8)
            prog%code(pc)%generic_id=prog%ng+1
        end select
        call verify_frontend(src,prog,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source verifier')
        diag=diagnostic_t()
        call execute_program(prog,diag)
        call expect((diag%code==0).eqv.(i==0),'runtime interface/call verifier')
    end do
    print *, 'PASS: complete named external interface guard mutations'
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
