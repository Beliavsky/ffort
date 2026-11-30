! SPDX-License-Identifier: MIT
program test_intrinsic_owning_runtime_guards
    use, intrinsic :: iso_fortran_env, only: int64, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: cell'//nl//'integer :: used=5, undefined'//nl// &
        'real(8),allocatable :: x(:)'//nl//'character(20),allocatable :: label(:)'//nl//'end type'//nl// &
        'contains'//nl//'subroutine read_rows(a)'//nl//'type(cell),intent(in)::a(:)'//nl// &
        'if (size(a)/=6 .or. lbound(a,1)/=1) error stop 1'//nl// &
        'if (size(a(1)%x)/=4950 .or. a(1)%x(1)/=2.0_8) error stop 2'//nl// &
        'if (.not.allocated(a(1)%label)) error stop 3'//nl// &
        'if (size(a(1)%label)/=0) error stop 4'//nl// &
        'call read_one(a(1))'//nl//'end subroutine'//nl// &
        'subroutine read_one(one)'//nl//'type(cell),intent(in)::one'//nl// &
        'if (one%used/=5) error stop 5'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(cell),allocatable::rows(:)'//nl//'type(cell)::sample'//nl//'integer::i'//nl// &
        'allocate(rows(6))'//nl//'allocate(sample%x(4950))'//nl//'allocate(sample%label(1:0))'//nl// &
        'sample%x=2.0_8'//nl//'do i=1,4'//nl//'rows(i)=sample'//nl//'end do'//nl// &
        'call read_rows(rows)'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: trial,k,cell,projected,seeding,loop_arg,selected,selected_dummy,whole,whole_dummy,base
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse succeeds')
    call execute_program(p,d,max_steps=1500000_int64)
    call expect(d%code==0,'bounded owning-record baseline succeeds')
    cell=0;projected=0;seeding=0;loop_arg=0;selected=0;selected_dummy=0;whole=0;whole_dummy=0
    do k=1,p%nt
        if(p%derived_types(k)%name=='cell')cell=k
    end do
    do k=1,p%ne
        if(valid_intrinsic_owning_component_array(p,k))then
            if(p%expressions(k)%typ==ty_real)projected=k
        end if
    end do
    do k=1,p%nc
        if(valid_intrinsic_owning_element_assignment(p,p%code(k)))seeding=k
        if(p%code(k)%op==op_do)loop_arg=p%code(k)%b
        if(p%code(k)%op/=op_call)cycle
        select case(p%procedures(p%code(k)%symbol)%name)
        case('read_rows')
            whole=p%code(k)%items(1)
            whole_dummy=p%procedures(p%code(k)%symbol)%args(1)
        case('read_one')
            selected=p%code(k)%items(1)
            selected_dummy=p%procedures(p%code(k)%symbol)%args(1)
        end select
    end do
    call expect(min(cell,projected,seeding,loop_arg,selected,selected_dummy,whole,whole_dummy)>0,'find lane nodes')
    call expect(p%expressions(loop_arg)%kind==ex_literal.and.p%expressions(loop_arg)%value%i==4,'find loop upper bound')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%symbols(whole_dummy)%dummy_intent=3
        case(2)
            bad%symbols(selected_dummy)%dummy_intent=2
        case(3)
            bad%expressions(selected)%parenthesized=.true.
        case(4)
            bad%expressions(projected)%left=projected
        case(5)
            bad%expressions(projected)%real_kind=4
        case(6)
            bad%code(seeding)%b=0
        case(7)
            bad%expressions(loop_arg)%value%i=5
        case(8)
            base=bad%expressions(selected)%left
            bad%expressions(base)%value%i=7
        case(9)
            bad%derived_types(cell)%component_lengths(4)=19
        case(10)
            bad%expressions(whole)%rank=0
        end select
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=1500000_int64)
        call expect(d%code==2,'runtime rejects malformed association, descriptor, cap, or index')
        if(trial==7)call expect(index(d%message,'derived array frame storage limit')>0,'specific aggregate cap')
        if(trial==8)call expect(index(d%message,'out of bounds')>0,'specific bounds check')
    end do
    print '(a)','PASS: ten intrinsic-owning runtime mutations, including live cap and bounds'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',what
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
