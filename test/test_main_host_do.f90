! SPDX-License-Identifier: MIT
program test_main_host_do
    use fi_ir, only: program_t, diagnostic_t, op_next
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog, mutated
    type(diagnostic_t) :: diag
    integer :: pc, k, trial
    character, parameter :: lf=achar(10)
    character(*), parameter :: source = 'program demo'//lf// &
        'implicit none'//lf//'integer :: i'//lf//'call worker()'//lf//'contains'//lf// &
        'subroutine worker()'//lf//'integer :: j'//lf//'outer: do i=1,3'//lf// &
        'block'//lf//'j=i'//lf//'end block'//lf//'end do outer'//lf// &
        'if(i/=4) error stop 4'//lf//'end subroutine worker'//lf//'end program'

    trial=0
    call parse_subset(source,prog,diag)
    call expect(diag%code==0,'parser accepts main-host counted DO')
    call verify_frontend(source,prog,diag)
    call expect(diag%code==0,'adapter accepts actual source and closing edge')
    call execute_program(prog,diag)
    call expect(diag%code==0,'runtime accepts counted DO and updates host cell')

    pc=0
    do k=1,prog%nc
        if(prog%code(k)%op==op_next.and.prog%code(k)%symbol>0)pc=k
    end do
    call expect(pc>0.and.prog%nb>=1,'locate counted DO closing edge and nested BLOCK')
    do trial=1,3
        mutated=prog
        select case(trial)
        case(1)
            mutated%code(pc)%construct_name='forged'
        case(2)
            mutated%code(pc)%lexical_block=1
        case(3)
            mutated%code(pc)%b=prog%code(prog%code(pc)%a)%a
        end select
        diag=diagnostic_t()
        call verify_frontend(source,mutated,diag)
        call expect(diag%code==1,'adapter refuses forged closing metadata')
        call expect(allocated(diag%message),'adapter identifies reason')
        call expect(index(diag%message,'counted DO closing edge identity differs')>0,'specific closing edge diagnostic')
        diag=diagnostic_t()
        call execute_program(mutated,diag)
        call expect(diag%code==2,'independent runtime refuses forged closing metadata')
    end do
    print '(a)','PASS: main-host counted DO and three malformed closing edges'
contains
    subroutine expect(ok, message)
        logical, intent(in) :: ok
        character(*), intent(in) :: message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
