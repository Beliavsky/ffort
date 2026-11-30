! SPDX-License-Identifier: MIT
program test_block_scope
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer::x,i'//nl//'x=7'//nl//'outer:block'//nl// &
        'integer::x'//nl//'x=3'//nl//'inner:block'//nl// &
        'integer::y(2)'//nl//'y=x'//nl//'do i=1,2'//nl// &
        'if(i==2)exit outer'//nl//'end do'//nl// &
        'end block inner'//nl//'endblock outer'//nl//'print *,x'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: checks=0,j,k=0,local_symbol,local_expr,exit_pc,entry,last
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parse')
    d=diagnostic_t();call verify_frontend(source,p,d)
    call expect(d%code==0,'baseline frontend')
    call expect(p%nb==2,'two lexical scopes')
    call expect(p%blocks(1)%parent==0.and.p%blocks(2)%parent==1,'parent hierarchy')
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'baseline runtime')
    local_symbol=0;local_expr=0;exit_pc=0
    do j=1,p%ns
        if(p%symbols(j)%lexical_block==2)local_symbol=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%lexical_block==2)local_expr=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_exit.and.p%code(j)%d==1)exit_pc=j
    end do
    call expect(local_symbol>0.and.local_expr>0.and.exit_pc>0,'owned roots found')
    entry=p%blocks(2)%first;last=p%blocks(2)%last
    do k=1,21
        bad=p
        select case(k)
        case(1);bad%nb=-1
        case(2);bad%nb=size(bad%blocks)+1
        case(3);bad%blocks(2)%parent=2
        case(4);bad%blocks(1)%parent=2
        case(5);bad%blocks(2)%first=0
        case(6);bad%blocks(2)%last=entry-1
        case(7);bad%blocks(2)%scope=bad%np+1
        case(8);bad%code(entry)%a=0
        case(9);bad%code(entry)%target=entry
        case(10);bad%code(last)%a=1
        case(11);bad%code(last)%target=last
        case(12);bad%code(entry)%lexical_block=1
        case(13);bad%symbols(local_symbol)%lexical_block=bad%nb+1
        case(14);bad%expressions(local_expr)%lexical_block=bad%nb+1
        case(15);bad%code(exit_pc)%lexical_block=bad%nb+1
        case(16);bad%code(exit_pc)%target=entry
        case(17);bad%code(exit_pc)%a=last
        case(18);bad%blocks(2)%name='wrong'
        case(19);bad%blocks(2)%line=bad%blocks(2)%line+1
        case(20);bad%blocks(2)%end_line=bad%blocks(2)%end_line-1
        case(21);bad%symbols(local_symbol)%lexical_block=0
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'mutated block source/IR rejected')
        if(k<=17)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=100000_int64)
            call expect(d%code/=0,'mutated block runtime rejected')
        endif
    enddo
    d=diagnostic_t();call verify_frontend(source,p,d)
    call expect(d%code==0,'healthy retry frontend')
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'healthy retry runtime')
    print *,'BLOCK independent native checks:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,label,'mutation=',k
            if(allocated(d%message))print *,d%message
            error stop 1
        endif
    end subroutine
end program
