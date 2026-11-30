! SPDX-License-Identifier: MIT
program test_internal_vector_numeric_row
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl//'integer :: m(2,2)'//nl// &
        'call fill(m)'//nl//'if (any(m(2,:)/=[1,2])) error stop 1'//nl// &
        'contains'//nl//'subroutine fill(x)'//nl//'integer, intent(out) :: x(:,:)'//nl// &
        'character(20) :: text'//nl//'character(1), allocatable :: words(:)'//nl//'integer :: i, ios'//nl// &
        'allocate(words(2))'//nl//'i=2'//nl//'x=0'//nl//"text='ab,,1,2'"//nl// &
        'read(text,*,iostat=ios) words,x(i,:)'//nl//'if (ios/=0) error stop 2'//nl// &
        "text='3,4'"//nl//'read(text,*) x(1,:)'//nl//'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    integer :: j,k,n,pc,sole,head,row,a,b,axis,stat
    pc=0;sole=0;n=0;j=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest')
    do k=1,p%nc
        if(p%code(k)%op/=op_read_internal)cycle
        if(size(p%code(k)%items)==2)then
            pc=k
        else
            sole=k
        end if
    end do
    call require(pc>0.and.sole>0,'find both forms')
    head=p%code(pc)%items(1);row=p%code(pc)%items(2)
    a=p%expressions(head)%symbol;b=p%expressions(row)%symbol;axis=p%expressions(row)%left
    stat=p%expressions(p%code(pc)%b)%symbol
    call require(valid_internal_mixed_numeric_row(p,p%code(pc)),'validate vector form')
    call require(valid_internal_mixed_numeric_row(p,p%code(sole)),'validate sole row form')
    call execute_program(p,d)
    call require(d%code==0,'execute both')
    do j=1,18
        q=p
        select case(j)
        case(1);q%code(pc)%items=[row,head]
        case(2);q%expressions(head)%parenthesized=.true.
        case(3);q%symbols(a)%is_target=.true.
        case(4);q%symbols(a)%character_len=2
        case(5);q%symbols(a)%deferred_character=.true.
        case(6);q%symbols(b)%dummy_intent=1
        case(7);q%symbols(b)%dummy_intent=3
        case(8);q%symbols(b)%is_optional=.true.
        case(9);q%symbols(b)%is_target=.true.
        case(10);q%symbols(b)%assumed_shape=.false.
        case(11);q%symbols(b)%is_allocatable=.true.
        case(12);q%expressions(row)%left2=axis
        case(13);q%expressions(axis)%symbol=stat
        case(14);q%code(pc)%format='(A)'
        case(15);q%procedures(p%code(pc)%scope)%args=[a]
        case(16);q%procedures(p%code(pc)%scope)%args=[b,b]
        case(17);q%symbols(a)%length_expr=huge(0)
        case(18);q%symbols(a)%length_expr=axis
        end select
        call require(.not.valid_internal_mixed_numeric_row(q,q%code(pc)),'reject malformed metadata')
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject malformed metadata at source binding')
        d=diagnostic_t()
        call execute_program(q,d)
        call require(d%code/=0,'reject malformed metadata at runtime')
    end do
    q=p
    q%expressions(head)%column=q%expressions(head)%column+1
    call require(valid_internal_mixed_numeric_row(q,q%code(pc)),'structural proof does not use source span')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject moved CHARACTER occurrence')
    write(error_unit,'(a,i0)')'PASS: internal vector/row assertions: ',n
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
