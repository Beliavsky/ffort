! SPDX-License-Identifier: MIT
program test_deferred_component_budget
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::head='module m'//nl//'type::box'//nl// &
        'character(:),allocatable:: names(:)'//nl//'character(4),allocatable:: fixed(:)'//nl// &
        'real,allocatable:: x(:)'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'type(box)::a,b'//nl//'integer(kind=8)::n'//nl
    character(:),allocatable::body
    type(program_t)::p
    type(value_t)::v,bad
    type(diagnostic_t)::d
    integer::i,j,checks
    logical::good
    checks=0
    do i=1,13
        good=.true.
        select case(i)
        case(1)
            body='n=7'//nl//'allocate(character(n)::a%names(-1:1))'//nl// &
                "a%names='abcdefghi'"//nl//'b=a'//nl//'deallocate(a%names)'//nl// &
                'if(len(b%names)/=7.or.size(b%names)/=3) error stop 10'//nl// &
                "if(b%names(-1)/='abcdefg') error stop 11"
        case(2)
            body='n=-7'//nl//'allocate(character(n)::a%names(2))'//nl// &
                "a%names='ignored'"//nl//'b=a'//nl// &
                'if(size(b%names)/=2.or.len(b%names)/=0) error stop 20'
        case(3)
            body='allocate(character(65536)::a%names(0))'//nl//'b=a'//nl// &
                'deallocate(a%names)'//nl//'if(size(b%names)/=0.or.len(b%names)/=65536) error stop 30'
        case(4)
            body='n=65537'//nl//'allocate(character(n)::a%names(0))'
            good=.false.
        case(5)
            body='n=huge(n)'//nl//'allocate(character(n)::a%names(0))'
            good=.false.
        case(6)
            body='allocate(character(1000)::a%names(60))'//nl//'allocate(a%x(350))'
        case(7)
            body='allocate(character(1000)::a%names(60))'//nl//'allocate(a%x(350))'//nl// &
                'allocate(a%fixed(0))'
            good=.false.
        case(8)
            body='allocate(character(11)::a%names(1))'//nl//"a%names(1)='old'"//nl// &
                'deallocate(a%names)'//nl//'allocate(character(3)::a%names(1))'//nl// &
                "a%names(1)='new'"//nl// &
                "if(len(a%names)/=3.or.a%names(1)/='new') error stop 80"
        case(9)
            body='allocate(character(9)::a%names(1))'
        case(10)
            body='allocate(a%fixed(1))'
        case(11)
            body='allocate(character(9)::a%names(1))'
        case(12)
            body='allocate(character(3)::a%names(1))'//nl// &
                'allocate(character(4)::b%names(1))'//nl// &
                "b%names='abcd'"//nl//'a%names=b%names'
            good=.false.
        case(13)
            body='allocate(character(0)::a%names(2))'//nl// &
                "if(a%names(1)/='') error stop 130"//nl//'b=a'//nl// &
                "if(b%names(2)/='') error stop 131"
        end select
        call parse(body)
        select case(i)
        case(9,10,11)
            do j=1,p%nc
                if(p%code(j)%op==op_allocate)exit
            end do
            if(j>p%nc)error stop 'allocation instruction absent'
            if(i==9)then
                p%code(j)%b=0
            else if(i==10)then
                p%code(j)%b=p%code(j)%items(2)
            else
                p%expressions(p%code(j)%b)%typ=ty_real
            end if
            good=.false.
        end select
        call execute_program(p,d)
        call require((d%code==0).eqv.good,'execution status')
    end do

    ! Probe real payload validation rather than a blanket rejection: main has
    ! no calls and a well-formed inbound value must pass the ingress sweep.
    call parse('')
    v%tag=ty_derived_base+1
    allocate(v%record)
    allocate(v%record%components(3),v%record%component_defined(3))
    v%record%component_defined=.true.
    v%record%components(1)%tag=ty_character
    v%record%components(2)%tag=ty_character
    v%record%components(3)%tag=ty_real
    allocate(v%record%components(1)%array)
    associate(a=>v%record%components(1)%array)
        a%rank=1;a%lower=[1_int64,1_int64];a%upper=[0_int64,1_int64]
        a%character_len=5
        allocate(character(5)::a%characters(0))
        allocate(a%defined(0))
    end associate
    do i=13,19
        bad=v
        associate(a=>bad%record%components(1)%array)
            select case(i)
            case(13)
                ! Positive control: empty storage retains its descriptor length.
            case(14);a%character_len=4
            case(15);a%character_len=-1
            case(16)
                a%character_len=65537
                deallocate(a%characters)
                allocate(character(65537)::a%characters(0))
            case(17);allocate(a%integers(0))
            case(18);deallocate(a%defined)
            case(19)
                bad%record%components(2)=bad%record%components(1)
                ! Deferred payload length is 5, but second field is fixed 4.
            end select
        end associate
        d=diagnostic_t()
        call execute_program(p,d,argument_values=[bad])
        call require((d%code==0).eqv.(i==13),'ingress status')
        if(i/=13)then
            if(.not.allocated(d%message))error stop 'expected payload diagnostic'
            call require(index(d%message,'payload')>0,'ingress payload diagnostic')
        end if
    end do
    print *, 'PASS: deferred component budget checks:',checks
contains
    subroutine parse(s)
        character(*),intent(in)::s
        d=diagnostic_t()
        call parse_subset(head//s//nl//'end program'//nl,p,d)
        call require(d%code==0,'parse')
    end subroutine
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(.not.ok)then
            print *, i,label
            if(allocated(d%message))print *, d%message
            error stop 'deferred component budget test'
        end if
        checks=checks+1
    end subroutine
end program
