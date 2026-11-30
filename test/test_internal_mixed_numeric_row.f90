! SPDX-License-Identifier: MIT
program test_internal_mixed_numeric_row
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'character(30) :: text'//nl//'character(3) :: c(2)'//nl//'integer :: v(2,3), i, ios'//nl// &
        'i=2'//nl//'v=-1'//nl//"c='old'"//nl//"text='abc,1,,3'"//nl// &
        'read(text,*,iostat=ios)c(i),v(i,:)'//nl// &
        "if (ios/=0.or.c(1)/='old'.or.c(2)/='abc') error stop 1"//nl// &
        'if (any(v(1,:)/=-1).or.any(v(2,:)/=[1,-1,3])) error stop 2'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    integer :: pc,j,n,first,row,stat,source_symbol,a,b,axis
    pc=0;n=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest')
    do j=1,p%nc
        if(p%code(j)%op==op_read_internal)pc=j
    end do
    call require(pc>0,'find READ')
    first=p%code(pc)%items(1);row=p%code(pc)%items(2)
    a=p%expressions(first)%symbol;b=p%expressions(row)%symbol
    axis=p%expressions(row)%left
    stat=p%expressions(p%code(pc)%b)%symbol
    source_symbol=p%expressions(p%code(pc)%a)%symbol
    call require(valid_internal_mixed_numeric_row(p,p%code(pc)),'valid IR')
    call execute_program(p,d)
    call require(d%code==0,'execute')
    do j=1,15
        q=p
        select case(j)
        case(1); q%code(pc)%items=[row,first]
        case(2); q%code(pc)%items=[first,huge(0)]
        case(3); q%expressions(first)%symbol=source_symbol
        case(4); q%expressions(first)%parenthesized=.true.
        case(5); q%symbols(a)%is_target=.true.
        case(6); q%symbols(b)%is_dummy=.true.
        case(7); q%symbols(b)%is_optional=.true.
        case(8); q%expressions(row)%triplet(2)=.false.
        case(9); q%expressions(row)%left2=axis
        case(10);q%expressions(axis)%symbol=stat
        case(11);q%expressions(p%expressions(first)%left)%symbol=stat
        case(12);q%code(pc)%format='(a)'
        case(13);q%code(pc)%op=op_read_external
        case(14);q%symbols(source_symbol)%is_allocatable=.true.
        case(15);q%symbols(stat)%is_saved=.true.
        end select
        call require(.not.valid_internal_mixed_numeric_row(q,q%code(pc)),'reject mixed shape/alias')
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'source rejects forged shape/alias')
        d=diagnostic_t()
        call execute_program(q,d)
        call require(d%code/=0,'runtime rejects forged shape/alias')
    end do
    q=p
    q%expressions(row)%column=q%expressions(row)%column+1
    call require(valid_internal_mixed_numeric_row(q,q%code(pc)),'source occurrence differs, structural shape valid')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'source rejects reassigned occurrence')
    write(error_unit,'(a,i0)')'PASS: mixed internal READ assertions: ',n
contains
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        n=n+1
        if(ok)return
        write(error_unit,'(a,i0,2a)')'FAIL ',j,': ',label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end program
