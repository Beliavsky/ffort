! SPDX-License-Identifier: MIT
program test_main_host_readonly_sections_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir, only: program_t,diagnostic_t,valid_main_host_matrix_section,ex_section,op_call
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
        'module m'//nl//'contains'//nl//'subroutine see(a,b)'//nl// &
        'real,intent(in)::a(:,:),b(:,:)'//nl//'if(a(1,1)/=7.0.or.b(1,1)/=9.0)error stop 4'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m,only:see'//nl// &
        'real,allocatable::x(:,:,:),z(:,:,:)'//nl//'integer :: i,j'//nl// &
        'allocate(x(1,2,1),z(1,2,1))'//nl//'x=7.0'//nl//'z=9.0'//nl//'i=1'//nl//'j=2'//nl// &
        'call work()'//nl//'contains'//nl//'subroutine work()'//nl// &
        'call see(x(:,i,:), &'//nl//'         z(:,j,:))'//nl//'end subroutine'//nl//'end program'//nl
    type(program_t)::valid, bad
    type(diagnostic_t)::diag
    integer::i, pc, a, b
    call parse_subset(source,valid,diag)
    call need(diag%code==0,'parse source')
    call verify_frontend(source,valid,diag)
    call need(diag%code==0,'verify source')
    call execute_program(valid,diag)
    call need(diag%code==0,'execute healthy detachment')
    pc=0
    do i=1,valid%nc
        if(valid%code(i)%op/=op_call.or.valid%code(i)%scope==0)cycle
        pc=i;exit
    end do
    call need(pc/=0,'find direct session CALL')
    a=valid%code(pc)%items(1); b=valid%code(pc)%items(2)
    call need(valid_main_host_matrix_section(valid,a).and.valid_main_host_matrix_section(valid,b),'both exact detached sections')
    call need(valid%expressions(a)%kind==ex_section,'canonical section expression')
    bad=valid;bad%expressions(a)%symbol=bad%expressions(b)%symbol
    call source_reject('forged main owner under exact outer slot')
    bad=valid;bad%expressions(b)%left2=bad%expressions(a)%left2
    call source_reject('otherwise valid selector must belong to its own actual slot')
    bad=valid;bad%expressions(a)%line=bad%expressions(b)%line
    bad%expressions(a)%column=bad%expressions(b)%column
    call source_reject('forged continuation physical position')
    bad=valid;bad%expressions(a)%right=bad%expressions(a)%left2
    call need(.not.valid_main_host_matrix_section(bad,a),'bounded triplet not a full axis')
    call runtime_reject('runtime forbids altered selector shape')
    bad=valid;bad%expressions(a)%left2=a
    call need(.not.valid_main_host_matrix_section(bad,a),'cycle fails structural proof')
    call runtime_reject('runtime forbids cyclic selector')
    bad=valid;bad%symbols(valid%procedures(valid%code(pc)%symbol)%args(1))%dummy_intent=3
    call runtime_reject('runtime never admits writable association for detached input')
    print '(a)','PASS: 3 source occurrence and 3 runtime malformed/permission guards'
contains
    subroutine need(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        write(error_unit,'(a)')label
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
    subroutine source_reject(label)
        character(*),intent(in)::label
        diag=diagnostic_t();call verify_frontend(source,bad,diag)
        call need(diag%code/=0,label)
    end subroutine
    subroutine runtime_reject(label)
        character(*),intent(in)::label
        diag=diagnostic_t();call execute_program(bad,diag)
        call need(diag%code/=0,label)
    end subroutine
end program
