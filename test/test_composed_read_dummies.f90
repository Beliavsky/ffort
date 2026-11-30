! SPDX-License-Identifier: MIT
program test_composed_read_dummies
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program,input_unit_t
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'real(8) :: a(2,2,2)'//nl//'integer :: s'//nl//'call fill(a,s)'//nl// &
        'if(s/=0.or.any(a(2,1,:)/=[3.0_8,4.0_8])) error stop 1'//nl// &
        'if(any(a(1,:,:)/=-8.0_8).or.any(a(:,2,:)/=-8.0_8)) error stop 2'//nl// &
        'contains'//nl//'subroutine fill(x,ios)'//nl//'integer, parameter :: u=27'//nl// &
        'real(8), intent(out) :: x(:,:,:)'//nl//'integer, intent(out) :: ios'//nl// &
        'character(3) :: left,right,tail'//nl//'x=-8'//nl// &
        'read(u,*,iostat=ios) left,right,x(2,1,:),tail'//nl// &
        "if(ios==0.and.(left/='ab'.or.right/='cd'.or.tail/='ef')) error stop 3"//nl// &
        'end subroutine'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    type(input_unit_t) :: inputs(1)
    integer :: pc,k,j,n,row,base,stat,owner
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
    row=p%code(pc)%items(3);base=p%expressions(row)%symbol;owner=p%code(pc)%scope
    stat=p%expressions(p%code(pc)%b)%symbol
    ok=valid_external_read(p,p%code(pc),composed)
    call require(ok.and.composed,'validate mixed OUT targets')
    inputs(1)=input_unit_t(unit=27,data='ab,cd,3,4,ef'//nl)
    call execute_program(p,d,input_units=inputs)
    call require(d%code==0,'run and copy out array and status')
    do j=1,12
        q=p
        select case(j)
        case(1);q%symbols(base)%is_optional=.true.
        case(2);q%symbols(base)%is_target=.true.
        case(3);q%symbols(base)%assumed_shape=.false.
        case(4);q%symbols(base)%dummy_intent=1
        case(5);q%symbols(base)%dummy_intent=3
        case(6);q%symbols(base)%is_allocatable=.true.
        case(7);q%symbols(stat)%is_optional=.true.
        case(8);q%symbols(stat)%dummy_intent=3
        case(9);q%symbols(stat)%is_target=.true.
        case(10);q%procedures(owner)%args=[stat,stat]
        case(11);q%symbols(base)%upper_bound3=1
        case(12);q%symbols(stat)%upper_bound=0
        end select
        ok=valid_external_read(q,q%code(pc),composed)
        call require(.not.ok.and..not.composed,'reject malformed argument descriptor')
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject malformed source binding')
    end do
    q=p
    q%expressions(q%code(pc)%b)%column=q%expressions(q%code(pc)%b)%column+1
    ok=valid_external_read(q,q%code(pc),composed)
    call require(ok.and.composed,'structural proof does not rely on source span')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject moved IOSTAT source occurrence')
    write(error_unit,'(a,i0)')'PASS: composed READ OUT argument assertions: ',n
contains
    subroutine require(matches,label)
        logical,intent(in)::matches
        character(*),intent(in)::label
        n=n+1
        if(matches)return
        write(error_unit,'(a,i0,2a)')'FAIL ',j,': ',label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end program
