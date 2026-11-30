! SPDX-License-Identifier: MIT
program test_deferred_component_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type t'//nl// &
        'character(:),allocatable::index(:)'//nl//'character(2),allocatable::y(:)'//nl// &
        'end type'//nl//'end module'//nl//'program main'//nl//'use m'//nl// &
        'type(t)::a'//nl//'integer :: n'//nl//'n=4'//nl// &
        'allocate(character(len=n+1)::a%index(2))'//nl// &
        "a%index(1)='hello'"//nl//'print *,a%index(1)'//nl//'deallocate(a%index)'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,k,a,b,e
    do j=0,9
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'deferred component fixture did not parse'
        end if
        a=0;b=0;e=0
        do k=1,p%nc
            if(p%code(k)%op==op_allocate)a=k
            if(p%code(k)%op==op_deallocate)b=k
        end do
        do k=1,p%ne
            if(p%expressions(k)%kind==ex_component_element)e=k
        end do
        if(min(a,b,e)<1)error stop 'deferred component fixture metadata missing'
        select case(j)
        case(1)
            p%derived_types(1)%component_deferred_character(1)=.false.
        case(2)
            p%derived_types(1)%component_lengths(1)=5
        case(3)
            p%code(a)%component=2
        case(4)
            p%code(a)%b=0
        case(5)
            p%code(a)%b=p%code(a)%items(2)
        case(6)
            p%code(b)%b=p%code(a)%b
        case(7)
            p%expressions(e)%character_len=5
        case(8)
            p%expressions(p%expressions(e)%left)%character_len=5
        case(9)
            ! A self-consistent forged deferred schema still conflicts with
            ! the fixed-length declaration's independent source occurrence.
            p%derived_types(1)%component_deferred_character(2)=.true.
            p%derived_types(1)%component_lengths(2)=-1
            p%derived_types(1)%component_length_exprs(2)=0
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(j==0))then
            print *, 'Unexpected deferred component frontend result',j,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 10 deferred component frontend metadata checks'
end program
