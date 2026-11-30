! SPDX-License-Identifier: MIT
program test_internal_optional_matrix_guards
    use, intrinsic :: iso_fortran_env, only:error_unit, int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
       'module host_arrays'//nl// &
       'implicit none'//nl//'contains'//nl// &
       'subroutine work(pred,resid)'//nl// &
       'real(8),intent(out),optional::pred(:,:),resid(:,:)'//nl// &
       'call inner()'//nl//'contains'//nl// &
       'subroutine inner()'//nl// &
       'if(present(pred))pred=4.0_8'//nl// &
       'if(present(resid))resid=6.0_8'//nl// &
       'end subroutine'//nl//'end subroutine'//nl//'end module'//nl// &
       'program p'//nl//'use host_arrays,only:work'//nl// &
       'implicit none'//nl//'real(8)::a(1,1),b(1,1)'//nl// &
       'call work(resid=b)'//nl//'if(any(b/=6.0_8))error stop 1'//nl// &
       'call work(a)'//nl//'if(any(a/=4.0_8))error stop 2'//nl// &
       'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,s,r,arg,call_expr,store_pc,trial

    trial=0
    call parse_subset(source,p,diag)
    call require(diag%code==0,'bounded profile parses')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'producer agrees with source identities')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'isolated GNU-mode host association runs')

    s=0;r=0;arg=0;call_expr=0;store_pc=0
    do j=1,p%ns
        if(p%symbols(j)%name=='pred')s=j
        if(p%symbols(j)%name=='resid')r=j
    end do
    call require(min(s,r)>0,'found two distinct optional slots')
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_call.or.p%expressions(j)%op/='present')cycle
        if(.not.allocated(p%expressions(j)%args))cycle
        if(size(p%expressions(j)%args)/=1)cycle
        if(p%expressions(p%expressions(j)%args(1))%symbol/=s)cycle
        arg=p%expressions(j)%args(1);call_expr=j
    end do
    do j=1,p%nc
        if(p%code(j)%op/=op_assign.or.p%code(j)%symbol/=s)cycle
        store_pc=j
    end do
    call require(min(arg,call_expr,store_pc)>0,'found captured PRESENT and whole store roots')

    bad=p
    bad%expressions(arg)%symbol=r
    call require(valid_host_optional_matrix_uses(bad),'wrong same-frame owner remains structurally valid')
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'adapter independently rejects substituted lexical name')

    do trial=1,5
        bad=p
        select case(trial)
        case(1)
            bad%code(store_pc)%a=arg
        case(2)
            bad%code(store_pc)%b=bad%code(store_pc)%a
        case(3)
            bad%expressions(call_expr)%op='size'
        case(4)
            deallocate(bad%expressions(call_expr)%args)
            allocate(bad%expressions(call_expr)%args(0:0),source=arg)
        case(5)
            bad%symbols(s)%is_target=.true.
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native ingress or runtime rejects unsupported host authority')
    end do
    print '(a)','PASS: 6 lexical OPTIONAL source and native mutation guards'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',what
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
