! SPDX-License-Identifier: MIT
program test_unpack_guards
    use iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: src= &
        'program demo'//nl//'implicit none'//nl//'logical :: chosen(2,2)'//nl//'integer :: out(2,2)'//nl// &
        'chosen=reshape([.false.,.true.,.false.,.true.],[2,2])'//nl// &
        'out=unpack([3,7],chosen,11)'//nl//'if(out(2,2)/=7.or.out(1,1)/=11) error stop 1'//nl//'end program'
    type(program_t) :: good,bad
    type(diagnostic_t) :: diag
    integer :: e,root,trial

    trial=0
    call parse_subset(src,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(src,good,diag)
    call expect(diag%code==0,'adapter')
    call execute_program(good,diag,max_steps=10000_int64)
    call expect(diag%code==0,'execute')

    root=0
    do e=1,good%ne
        if(good%expressions(e)%kind==ex_call.and.good%expressions(e)%op=='unpack')root=e
    end do
    call expect(root>0,'UNPACK descriptor')
    do trial=1,6
        bad=good
        associate(x=>bad%expressions(root))
        select case(trial)
        case(1); x%args(3)=root
        case(2); x%args(2)=0
        case(3); x%rank=1
        case(4); x%dims(2)=2_int64
        case(5); x%intrinsic_mask=7
        case(6); x%real_kind=8
        end select
        end associate
        diag=diagnostic_t()
        call verify_frontend(src,bad,diag)
        call expect(diag%code/=0,'adapter must reject forged UNPACK metadata')
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call expect(diag%code/=0,'runtime must reject forged UNPACK metadata')
    end do
    print '(a)','PASS: six forged UNPACK contexts rejected in adapter and runtime'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program test_unpack_guards
