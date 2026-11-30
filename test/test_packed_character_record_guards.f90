! SPDX-License-Identifier: MIT
program test_packed_character_record_guards
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'character(*),parameter :: name="abc"'//nl// &
        'type :: cell'//nl//'integer :: code=3'//nl//'character(3) :: label=name'//nl// &
        'character(5) :: spare'//nl//'character(0) :: zero'//nl//'end type'//nl// &
        'type :: collection'//nl//'type(cell),allocatable:: a(:),b(:)'//nl// &
        'end type'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(collection) :: x'//nl//'allocate(x%a(-2:-1),x%b(1))'//nl// &
        'if(x%a(-2)%label/="abc".or.x%a(-1)%code/=3)error stop 1'//nl// &
        'x%a(-2)%label="d"'//nl//'if(x%a(-1)%label/="abc".or.x%a(-2)%label/="d  ")error stop 2'//nl// &
        'if(len(x%a(-2)%spare)/=5.or.len(x%a(-2)%zero)/=0)error stop 3'//nl// &
        'if(x%a(-2)%zero/="")error stop 4'//nl// &
        'x%b(1)%spare=x%a(-2)%label'//nl//'if(x%b(1)%spare/="d    ")error stop 5'//nl// &
        'deallocate(x%a)'//nl//'allocate(x%a(0))'//nl// &
        'if(.not.allocated(x%a).or.size(x%a)/=0)error stop 6'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,record_type,field,root,store,allocation,lit
    trial=0;record_type=0;field=0;root=0;store=0;allocation=0;lit=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parses mixed packed owned record')
    call execute_program(p,d,max_steps=80000_int64)
    call require(d%code==0,'independent fixed-width contents, defaults, definedness and empty reallocation')
    do j=1,p%nt
        if(p%derived_types(j)%name=='cell')record_type=j
    end do
    do j=1,p%ne
        if(.not.valid_record_component_field(p,j))cycle
        if(p%expressions(j)%typ/=ty_character.or.p%expressions(j)%symbol/=2.or.root/=0)cycle
        root=j;field=p%expressions(j)%left
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_assign_record_component_field.and.store==0)store=j
        if(p%code(j)%op==op_allocate.and.allocation==0)allocation=j
    end do
    call require(min(record_type,root,field,store,allocation)>0,'identify exact physical fields')
    lit=p%code(allocation)%items(2)
    call require(lit>0,'allocation upper root')
    do trial=1,9
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%character_len=4
        case(2)
            bad%derived_types(record_type)%component_lengths(2)=4
        case(3)
            bad%expressions(root)%symbol=3
            bad%expressions(root)%character_len=5
        case(4)
            bad%expressions(root)%typ=ty_integer
            bad%expressions(root)%character_len=-1
        case(5)
            bad%expressions(field)%left=field
        case(6)
            bad%expressions(root)%value=value_t(tag=ty_character,s='forged')
        case(7)
            bad%code(store)%b=bad%expressions(bad%code(store)%b)%left
        case(8)
            bad%derived_types(record_type)%component_lengths(3)=65536
        case(9)
            bad%expressions(lit)%kind=ex_literal
            bad%expressions(lit)%left=0
            bad%expressions(lit)%op=''
            bad%expressions(lit)%value=value_t(tag=ty_integer,i=3000_int64)
        end select
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=80000_int64)
        call require(d%code==2,'malformed metadata, undefined field or cap rejected')
        if(trial==3)call require(index(d%message,'undefined')>0,'same slot data is not defined')
        if(trial==9)call require(index(d%message,'65536 bytes')>0,'old component payload limit enforced')
    end do
    print '(a)','PASS: nine raw packed CHARACTER record guards'
contains
    subroutine require(ok,msg)
        logical,intent(in)::ok
        character(*),intent(in)::msg
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',msg
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
