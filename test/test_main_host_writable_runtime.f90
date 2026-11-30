! SPDX-License-Identifier: MIT
program test_main_host_writable_runtime
    use fi_ir, only: diagnostic_t, program_t, op_call, valid_main_host_writable_call
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
        'module vectors'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine fill(a,b,c)'//nl//'real,intent(in)::a(:)'//nl// &
        'real,intent(out)::b(:)'//nl//'integer,intent(out)::c'//nl// &
        'b=a+8.0'//nl//'c=23'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use vectors, only: fill'//nl//'implicit none'//nl// &
        'real::a(2),b(0:1)'//nl//'integer::c'//nl// &
        'a=[2.0,5.0]'//nl//'call host()'//nl// &
        'if(any(b/=[10.0,13.0]).or.c/=23)error stop 9'//nl//'contains'//nl// &
        'subroutine host()'//nl//'call fill(a,b,c)'//nl//'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: callpc,k,actual,actual_symbol,callee,dummy
    call parse_subset(source,p,d)
    call require(d%code==0,'parse valid host call')
    call verify_frontend(source,p,d)
    call require(d%code==0,'adapter verifies valid host call')
    callpc=0
    do k=1,p%nc
        if(p%code(k)%op/=op_call.or.p%code(k)%scope==0)cycle
        if(valid_main_host_writable_call(p,p%code(k)))callpc=k
    end do
    call require(callpc>0,'find complete host CALL proof')
    call require(valid_main_host_writable_call(p,p%code(callpc),2),'matching writable vector slot')
    call require(valid_main_host_writable_call(p,p%code(callpc),3),'matching writable INTEGER slot')
    call require(.not.valid_main_host_writable_call(p,p%code(callpc),1),'readonly slot not writable')
    call execute_program(p,d)
    call require(d%code==0,'run nonunit vector and integer copy-out')
    actual=p%code(callpc)%items(2)
    actual_symbol=p%expressions(actual)%symbol
    callee=p%code(callpc)%symbol
    dummy=p%procedures(callee)%args(2)

    bad=p
    bad%expressions(bad%code(callpc)%items(1))%symbol=actual_symbol
    ! Binding a different declaration of the same extent is illicit aliasing.
    call reject('aliased input identity')
    bad=p
    bad%expressions(actual)%extent=3
    call reject('forged actual size')
    bad=p
    bad%symbols(actual_symbol)%upper_bound=2
    call reject('forged owner bounds')
    bad=p
    bad%symbols(actual_symbol)%is_target=.true.
    call reject('possible shared target')
    bad=p
    bad%symbols(dummy)%is_optional=.true.
    call reject('optional writable dummy')
    bad=p
    bad%expressions(actual)%parenthesized=.true.
    call reject('nondefinable whole expression')
    bad=p
    bad%code(callpc)%third=actual
    call reject('extraneous opcode edge')
    bad=p
    bad%procedures(callee)%is_public=.false.
    call reject('non-public exact module binding')
    print '(a)','PASS: writable MAIN calls, eight malformed raw IR checks'
contains
    subroutine require(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        if(allocated(d%message))print '(a)',d%message
        error stop label
    end subroutine
    subroutine reject(label)
        character(*),intent(in) :: label
        call require(.not.valid_main_host_writable_call(bad,bad%code(callpc)),label)
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code==2,label)
    end subroutine
end program
