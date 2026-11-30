! SPDX-License-Identifier: MIT
program test_whole_rank2_assumed_size_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'contains'//nl// &
        'subroutine touch(x)'//nl//'real(8),intent(inout)::x(3,*)'//nl// &
        'x(1,2)=13.0_8'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:touch'//nl//'implicit none'//nl// &
        'real(8)::owner(-1:0,-2:-1)'//nl//'owner=1.0_8'//nl//'call touch(owner)'//nl// &
        'if(owner(-1,-2)/=1.0_8.or.owner(0,-1)/=13.0_8) error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,store,s,row,actual,formal,j,n
    pc=0;store=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse typed whole-owner remap')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest exact shape, CALL actual and scalar indices')
    call execute_program(p,d)
    call expect(d%code==0,'last mapped physical cell written under different leading extent')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
        if(p%code(j)%scope<=0.or.p%code(j)%op/=op_assign)cycle
        s=p%code(j)%symbol
        if(p%symbols(s)%rank==2.and.p%symbols(s)%assumed_size)store=j
    end do
    call expect(pc>0.and.store>0,'find actual and matrix store')
    actual=p%code(pc)%items(1)
    formal=p%procedures(p%code(pc)%symbol)%args(1)
    s=p%expressions(actual)%symbol
    row=p%code(store)%b
    call expect(row>0,'find row literal')
    do n=1,4
        bad=p
        select case(n)
        case(1)
            bad%expressions(actual)%parenthesized=.true.
        case(2)
            bad%symbols(s)%is_target=.true.
        case(3)
            bad%expressions(actual)%dims(1)=3
        case(4)
            bad%expressions(row)%value%i=2
        end select
        if(n<4)call expect(.not.valid_workspace_sequence_actual(bad,actual,formal,0),'reject forged whole-owner proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source verification rejects changed metadata')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects forged proof or last-column hole')
        if(n==4)then
            call expect(allocated(d%message),'precise capacity diagnostic')
            call expect(index(d%message,'partial final assumed-size column')>0,'bounds message names exact partial hole')
        end if
    end do
    print '(a)','PASS: whole rank-two owner remap and four forged proof/capacity guards'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a)',what
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
