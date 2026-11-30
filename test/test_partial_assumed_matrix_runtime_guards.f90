! SPDX-License-Identifier: MIT
program test_partial_assumed_matrix_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'contains'//nl// &
        'subroutine adjust(x)'//nl//'real(8)::x'//nl//'dimension x(2,*)'//nl// &
        'x(1,3)=13.0_8'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:adjust'//nl//'implicit none'//nl// &
        'real(8)::w(-2:3)'//nl//'w=1.0_8'//nl//'call adjust(w(-1))'//nl// &
        'if(w(-2)/=1.0_8.or.w(3)/=13.0_8) error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,store,s,row
    store=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse typed partial fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest exact shape, actual start and scalar indices')
    call execute_program(p,d)
    call expect(d%code==0,'valid last physical cell written and earlier prefix preserved')
    do j=1,p%nc
        if(p%code(j)%scope<=0.or.p%code(j)%op/=op_assign)cycle
        s=p%code(j)%symbol
        if(p%symbols(s)%rank==2.and.p%symbols(s)%assumed_size)store=j
    end do
    call expect(store>0,'found exact matrix store')
    row=p%code(store)%b
    call expect(row>0,'found row literal')
    bad=p
    bad%expressions(row)%value%i=2
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'changed lowered scalar index rejected by source verifier')
    d=diagnostic_t()
    call execute_program(bad,d)
    call expect(d%code/=0,'last-column hole rejected by physical capacity')
    call expect(allocated(d%message),'bounds diagnostic present')
    call expect(index(d%message,'partial final assumed-size column')>0,'precise physical-capacity bounds diagnostic')
    print '(a)','PASS: private partial assumed-size matrix valid cell and forged missing cell'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a)',what
        if(allocated(d%message)) print '(a)',d%message
        error stop 1
    end subroutine
end program
