! SPDX-License-Identifier: MIT
program test_external_character_vector_row
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer, parameter :: iu=21'//nl//'integer :: i, ios'//nl// &
        'character(1), allocatable :: words(:)'//nl//'character(8) :: matrix(2,3)'//nl// &
        'allocate(words(2))'//nl//'i=2'//nl//'read(iu,*,iostat=ios) words,matrix(i,:)'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    logical :: valid, composed
    integer :: pc,k,j,n,head,row,a,b,axis,stat
    pc=0;j=0;n=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest')
    do k=1,p%nc
        if(p%code(k)%op==op_read_external)pc=k
    end do
    call require(pc>0,'find READ')
    head=p%code(pc)%items(1);row=p%code(pc)%items(2)
    a=p%expressions(head)%symbol;b=p%expressions(row)%symbol;axis=p%expressions(row)%left
    stat=p%expressions(p%code(pc)%b)%symbol
    call require(valid_external_read(p,p%code(pc)),'validate external pair')
    do j=1,18
        q=p
        select case(j)
        case(1);q%code(pc)%items=[row,head]
        case(2);q%expressions(head)%parenthesized=.true.
        case(3);q%symbols(a)%is_target=.true.
        case(4);q%symbols(a)%character_len=2
        case(5);q%symbols(a)%deferred_character=.true.
        case(6);q%symbols(a)%length_expr=huge(0)
        case(7);q%symbols(a)%length_expr=axis
        case(8);q%symbols(b)%is_dummy=.true.
        case(9);q%symbols(b)%is_target=.true.
        case(10);q%symbols(b)%deferred_character=.true.
        case(11);q%symbols(b)%length_expr=q%symbols(a)%length_expr
        case(12);q%expressions(row)%left2=axis
        case(13);q%expressions(axis)%symbol=stat
        case(14);q%code(pc)%format='(A)'
        case(15);q%expressions(row)%triplet(1)=.true.
        case(16);q%expressions(row)%lexical_block=1
        case(17);q%symbols(a)%is_saved=.true.
        case(18);q%code(pc)%items=[head,row,head]
        end select
        valid=valid_external_read(q,q%code(pc),composed)
        if(j==1.or.j==12.or.j==18)then
            call require(valid.and.composed,'reordered, partial, or repeated array descriptors are structurally supported')
        else
            call require(.not.valid,'reject malformed metadata')
        end if
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject malformed metadata at source binding')
    end do
    q=p
    q%expressions(head)%column=q%expressions(head)%column+1
    call require(valid_external_read(q,q%code(pc)),'structural proof ignores occurrence')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject moved CHARACTER occurrence')
    q=p
    q%expressions(row)%column=q%expressions(row)%column+1
    call require(valid_external_read(q,q%code(pc)),'structural proof ignores section occurrence')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject moved row occurrence')
    write(error_unit,'(a,i0)')'PASS: external CHARACTER vector/row assertions: ',n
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
