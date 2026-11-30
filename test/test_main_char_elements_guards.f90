! SPDX-License-Identifier: MIT
program test_main_char_elements_guards
    use, intrinsic :: iso_fortran_env, only:error_unit, int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source= &
       'program host'//nl//'implicit none'//nl// &
       'character(len=4), allocatable :: val(:),replacement(:)'//nl// &
       'allocate(val(-1:1),replacement(-1:1))'//nl// &
       "val = ['once','good','last']"//nl// &
       "replacement = ['this','evil','fake']"//nl// &
       'call look(0)'//nl//'contains'//nl// &
       'subroutine look(i)'//nl//'integer, intent(in) :: i'//nl// &
       "if(val(i)/='good') error stop 1"//nl// &
       'end subroutine'//nl//'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,r,s,e

    call parse_subset(source,p,diag)
    call require(diag%code==0,'bounded profile parses')
    call verify_frontend(source,p,diag)
    call require(diag%code==0,'producer independently approves lexical element')
    call execute_program(p,diag,max_steps=10000_int64)
    call require(diag%code==0,'isolated MAIN array read runs')

    s=0;r=0;e=0
    do j=1,p%ns
        if(p%symbols(j)%name=='val')s=j
        if(p%symbols(j)%name=='replacement')r=j
    end do
    call require(min(s,r)>0,'found two distinct MAIN symbols')
    do j=1,p%ne
        if(.not.valid_main_host_char_element(p,j))cycle
        if(p%expressions(j)%symbol==s)e=j
    end do
    call require(e>0,'found captured scalar read')

    bad=p
    bad%expressions(e)%symbol=r
    call require(valid_main_host_char_element(bad,e),'substituted same-shape owner is structurally valid')
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'adapter independently rejects substituted nominal owner')

    bad=p
    bad%expressions(e)%column=bad%expressions(e)%column+1
    diag=diagnostic_t()
    call verify_frontend(source,bad,diag)
    call require(diag%code/=0,'adapter rejects shifted source occurrence')

    do j=1,4
        bad=p
        select case(j)
        case(1)
            bad%expressions(e)%scope=0
        case(2)
            bad%expressions(e)%character_len=3
        case(3)
            bad%expressions(e)%left=e
        case(4)
            bad%expressions(e)%right=bad%expressions(e)%left
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native ingress or runtime rejects invalid host read')
    end do
    print '(a)','PASS: 2 source occurrence guards and 4 independent runtime-IR guards'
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
