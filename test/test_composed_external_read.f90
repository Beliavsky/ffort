! SPDX-License-Identifier: MIT
program test_composed_external_read
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer, parameter :: iu=27'//nl//'integer :: i, ios, total'//nl// &
        'integer(8), allocatable :: times(:)'//nl//'real(8), allocatable :: xx(:,:)'//nl// &
        'character(4) :: names(2)'//nl// &
        'allocate(times(2),xx(2,2))'//nl//'i=2'//nl// &
        'read(iu,*,iostat=ios) times(i),names,xx(i,:),total'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    integer :: pc,k,j,n,el,ch,row,tail,a,b,axis,stat
    logical :: composed, ok
    pc=0;j=0;n=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest')
    do k=1,p%nc
        if(p%code(k)%op==op_read_external)pc=k
    end do
    call require(pc>0,'find READ')
    el=p%code(pc)%items(1);ch=p%code(pc)%items(2);row=p%code(pc)%items(3);tail=p%code(pc)%items(4)
    a=p%expressions(el)%symbol;b=p%expressions(row)%symbol;axis=p%expressions(row)%left
    stat=p%expressions(p%code(pc)%b)%symbol
    ok=valid_external_read(p,p%code(pc),composed)
    call require(ok.and.composed,'validate composed list')
    do j=1,14
        q=p
        select case(j)
        case(1);q%code(pc)%items=[el,ch,row,ch]
        case(2);q%expressions(ch)%parenthesized=.true.
        case(3);q%symbols(a)%is_target=.true.
        case(4);q%symbols(b)%is_dummy=.true.
        case(5);q%expressions(axis)%symbol=stat
        case(6);q%expressions(axis)%symbol=q%expressions(tail)%symbol
        case(7);q%expressions(p%expressions(el)%left)%symbol=q%expressions(tail)%symbol
        case(8);q%expressions(row)%left2=axis
        case(9);q%code(pc)%format='(A)'
        case(10);q%expressions(row)%triplet(1)=.true.
        case(11);q%expressions(row)%lexical_block=1
        case(12);q%symbols(a)%is_saved=.true.
        case(13);q%code(pc)%items(2)=huge(0)
        case(14);q%code(pc)%items(2)=q%code(pc)%b
        end select
        ok=valid_external_read(q,q%code(pc),composed)
        if(j==1.or.j==8)then
            call require(ok.and.composed,'selected array repeats/partial rows are structurally supported')
        else
            call require(.not.ok.and..not.composed,'reject malformed metadata')
        end if
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject malformed metadata at source binding')
    end do
    do j=15,18
        q=p
        k=q%code(pc)%items(j-14)
        q%expressions(k)%column=q%expressions(k)%column+1
        ok=valid_external_read(q,q%code(pc),composed)
        call require(ok.and.composed,'structural proof ignores occurrence')
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject reassigned occurrence')
    end do
    write(error_unit,'(a,i0)')'PASS: composed external READ assertions: ',n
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
