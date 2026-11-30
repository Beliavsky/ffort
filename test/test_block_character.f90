! SPDX-License-Identifier: MIT
program test_block_character
    use, intrinsic :: iso_fortran_env, only:int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl// &
        'integer::i'//nl//'character(len=:),allocatable::survivor(:)'//nl// &
        'do i=1,3'//nl//'block'//nl// &
        'character(len=3),allocatable::fixed(:)'//nl// &
        'character(len=:),allocatable::a(:)'//nl// &
        'if(allocated(a).or.allocated(fixed))error stop 1'//nl// &
        'if(len(fixed)/=3)error stop 2'//nl//'call fill(fixed)'//nl// &
        'call move_alloc(fixed,a)'//nl//'if(len(a)/=3)error stop 3'//nl// &
        "a=[character(len=5)::'xy','z']"//nl//'if(len(a)/=5)error stop 4'//nl// &
        'call move_alloc(a,survivor)'//nl//'end block'//nl//'end do'//nl// &
        'if(len(survivor)/=5.or.size(survivor)/=2)error stop 5'//nl// &
        "if(survivor(1)/='xy   ')error stop 6"//nl// &
        'contains'//nl//'subroutine fill(x)'//nl// &
        'character(len=3),allocatable,intent(out)::x(:)'//nl// &
        "allocate(x(2))"//nl//"x='abc'"//nl//'end subroutine'//nl//'end program'
    type(program_t)::p,bad,q
    type(diagnostic_t)::d
    integer::checks=0,k=0,j,a,f,selector
    character(32)::overcap
    character(:),allocatable::resource
    write(overcap,'(i0)')max_array_elements+1
    d=diagnostic_t();call parse_subset(source,p,d)
    call expect(d%code==0,'CHARACTER BLOCK baseline parses')
    d=diagnostic_t();call verify_frontend(source,p,d)
    call expect(d%code==0,'CHARACTER BLOCK baseline verifies')
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'fixed/deferred reentry, dummy copyout and MOVE_ALLOC survive')
    a=0;f=0;selector=0
    do j=1,p%ns
        if(p%symbols(j)%lexical_block==0)cycle
        if(p%symbols(j)%name=='a')a=j
        if(p%symbols(j)%name=='fixed')f=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%lexical_block==1.and.p%expressions(j)%kind==ex_literal.and. &
           p%expressions(j)%typ==ty_integer)selector=j
    end do
    call expect(min(a,f,selector)>0,'CHARACTER mutation roots located')
    do k=1,11
        bad=p
        select case(k)
        case(1);bad%symbols(a)%character_len=0
        case(2);bad%symbols(a)%length_expr=selector
        case(3);bad%symbols(a)%real_kind=8
        case(4);bad%symbols(a)%rank=0
        case(5);bad%symbols(a)%rank=4
        case(6);bad%symbols(a)%scope=1
        case(7);bad%symbols(a)%is_allocatable=.false.
        case(8);bad%symbols(a)%deferred_character=.false.
        case(9);bad%symbols(f)%deferred_character=.true.
        case(10);bad%symbols(f)%character_len=65537
        case(11);bad%symbols(f)%real_kind=8
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source verifier rejects mutated CHARACTER BLOCK metadata')
        d=diagnostic_t();call execute_program(bad,d,max_steps=100000_int64)
        call expect(d%code/=0,'runtime rejects mutated CHARACTER BLOCK metadata')
    end do
    resource='program p'//nl//'implicit none'//nl// &
        'character(len=:),allocatable::a(:)'//nl// &
        'allocate(character(len=65536)::a(256))'//nl// &
        'block'//nl//'character(len=1)::b(1)'//nl//'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code/=0,'dynamic CHARACTER plus fixed BLOCK byte overflow rejects')
    if(allocated(d%message))call expect(index(d%message,'byte limit')>0,'byte overflow diagnostic')
    resource='program p'//nl//'implicit none'//nl//'block'//nl// &
        'character(len=:),allocatable::a(:)'//nl//'allocate(character(len=65536)::a(256))'//nl// &
        'end block'//nl//'block'//nl//'character(len=65536)::b(256)'//nl// &
        'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code==0,'released CHARACTER block permits exact byte-cap reuse')
    resource='program p'//nl//'implicit none'//nl//'block'//nl// &
        'character(len=:),allocatable::a(:)'//nl// &
        'allocate(character(len=0)::a('//trim(overcap)//'))'//nl// &
        'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code/=0,'zero-length CHARACTER still obeys element cap')
    if(allocated(d%message))call expect(index(d%message,'element limit')>0,'element overflow diagnostic')
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'healthy retry after byte/element and malformed metadata failures')
    print *,'BLOCK CHARACTER native checks:',checks
contains
    subroutine parse_resource(text)
        character(*),intent(in)::text
        d=diagnostic_t();call parse_subset(text,q,d)
        call expect(d%code==0,'resource fixture parses')
    end subroutine
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,'mutation=',k
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
