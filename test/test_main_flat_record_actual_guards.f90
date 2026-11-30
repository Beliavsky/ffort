! SPDX-License-Identifier: MIT
program test_main_flat_record_actual_guards
    use, intrinsic :: iso_fortran_env, only:error_unit, int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
       'module kernel'//nl//'implicit none'//nl// &
       'type result'//nl//'real(8)::r2,rmse'//nl//'real(8)::aicc=-13.0_8'//nl//'end type'//nl// &
       'contains'//nl//'subroutine regress(actual,y,stats)'//nl// &
       'real(8),intent(in)::actual(:)'//nl//'real(8),intent(out),optional::y(:)'//nl// &
       'type(result),intent(out),optional::stats'//nl// &
       'if(present(stats))then'//nl//'stats%r2=2.0_8'//nl//'stats%rmse=3.0_8'//nl//'end if'//nl// &
       'if(present(y))y=actual'//nl//'end subroutine'//nl// &
       'subroutine confirm(stats)'//nl//'type(result),intent(in)::stats'//nl// &
       'if(stats%r2/=2.0_8.or.stats%aicc/=-13.0_8)error stop 1'//nl//'end subroutine'//nl//'end module'//nl// &
       'program host'//nl//'use kernel,only:result,regress,confirm'//nl//'implicit none'//nl// &
       'type(result)::rstat,other'//nl//'rstat%aicc=42.0_8'//nl//'call fit()'//nl// &
       'if(rstat%rmse/=3.0_8.or.other%aicc/=-13.0_8)error stop 2'//nl//'contains'//nl// &
       'subroutine fit()'//nl//'real(8), allocatable::y(:),x(:)'//nl// &
       'allocate(y(-1:1),x(-1:1))'//nl//'x=6.0_8'//nl//'call regress(x,stats=rstat,y=y)'//nl// &
       'if(any(y/=6.0_8))error stop 3'//nl//'call confirm(rstat)'//nl//'end subroutine'//nl//'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,k,rstat,other,e,pc,n,vs,d
    logical::writes

    call parse_subset(source,p,diag)
    call require(diag%code==0,'script parses')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'producer independently verifies both association directions')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'private vector and MAIN record are both returned')

    rstat=0;other=0;e=0;pc=0;n=0;vs=0;d=0
    do j=1,p%ns
        if(p%symbols(j)%name=='rstat')rstat=j
        if(p%symbols(j)%name=='other')other=j
    end do
    call require(min(rstat,other)>0,'found both same-nominal MAIN objects')
    do j=1,p%nc
        if(p%code(j)%op/=op_call.or..not.allocated(p%code(j)%items))cycle
        do k=1,size(p%code(j)%items)
            if(.not.valid_main_host_flat_record_call(p,p%code(j),k,writes,vs))cycle
            if(.not.writes)cycle
            e=p%code(j)%items(k);pc=j;n=k
            d=p%procedures(p%code(j)%symbol)%args(k)
            exit
        end do
        if(pc>0)exit
    end do
    call require(min(e,pc,n,vs,d)>0,'found exact MAIN writable slot and numeric companion')
    bad=p;bad%expressions(e)%symbol=other
    call require(valid_main_host_flat_record_call(bad,bad%code(pc),n),'substituted owner would pass structural proof')
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'adapter rejects changed nominal owner')

    bad=p;bad%expressions(e)%column=bad%expressions(e)%column+1
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'adapter rejects changed physical slot location')

    do j=1,4
        bad=p
        select case(j)
        case(1)
            bad%code(pc)%items(1)=p%code(pc)%items(vs)
        case(2)
            bad%expressions(e)%scope=0
        case(3)
            bad%symbols(d)%dummy_intent=3
        case(4)
            bad%symbols(rstat)%is_target=.true.
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'runtime rejects forged association before output commit')
    end do
    print '(a)','PASS: source owner/location and four runtime association guards'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(a)')what
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
