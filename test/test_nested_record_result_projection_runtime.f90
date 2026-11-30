! SPDX-License-Identifier: MIT
program test_nested_record_result_projection_runtime
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='module projected'//nl//'implicit none'//nl// &
        'type leaf'//nl//'integer :: tag=11'//nl//'integer :: pending'//nl//'end type'//nl// &
        'type ring'//nl//'type(leaf)::left,right'//nl//'integer :: marker=81'//nl//'end type'//nl// &
        'contains'//nl//'function fuse(seeds,other) result(r)'//nl// &
        'type(leaf),intent(in)::seeds(:),other(-7:)'//nl//'type(ring)::r(size(seeds))'//nl// &
        'r%left=seeds'//nl//'r%right=other'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use projected'//nl//'implicit none'//nl// &
        'type(leaf),allocatable::a(:),b(:)'//nl//'type(ring),allocatable::copy(:)'//nl// &
        'allocate(a(-1:0),b(-5:-4),copy(9:10))'//nl// &
        'a(-1)%tag=51'//nl//'b(-4)%tag=39'//nl//'b(-5)%pending=45'//nl//'copy=fuse(a,b)'//nl// &
        'if(copy(9)%left%tag/=51.or.copy(10)%right%tag/=39) error stop 10'//nl// &
        'if(copy(9)%right%pending/=45.or.copy(10)%marker/=81) error stop 11'//nl// &
        'deallocate(a,b)'//nl//'allocate(a(0:-1),b(-5:-6))'//nl//'copy=fuse(a,b)'//nl// &
        'if(size(copy)/=0) error stop 12'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,s,proc,root,source_root,source_symbol,bound_arg,t
    trial=0;pc=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parsed')
    do j=1,p%nc
        if(valid_record_result_projection(p,p%code(j)))then
            pc=j
            exit
        end if
    end do
    call require(pc>0,'projection instruction')
    s=p%code(pc)%symbol;proc=p%code(pc)%scope;source_root=p%code(pc)%a
    root=p%symbols(s)%upper_expr;source_symbol=p%expressions(source_root)%symbol
    bound_arg=p%expressions(root)%args(1);t=p%symbols(s)%typ-ty_derived_base
    call execute_program(p,d)
    call require(d%code==0,'runtime baseline retains bounds, defined sibling and zero extent')
    do trial=1,11
        bad=p
        select case(trial)
        case(1)
            bad%code(pc)%component=0
        case(2)
            bad%code(pc)%component=3
        case(3)
            bad%code(pc)%b=source_root
        case(4)
            bad%code(pc)%a=root
        case(5)
            bad%expressions(source_root)%parenthesized=.true.
        case(6)
            bad%expressions(source_root)%extent=2
        case(7)
            bad%symbols(source_symbol)%is_optional=.true.
        case(8)
            bad%expressions(root)%args(1)=root
        case(9)
            bad%expressions(bound_arg)%scope=0
        case(10)
            bad%derived_types(t)%component_allocatable(p%code(pc)%component)=.true.
        case(11)
            bad%symbols(s)%is_target=.true.
        end select
        call require(.not.valid_record_result_projection(bad,bad%code(pc)),'shared proof rejects malformed instruction/layout')
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime rejects malformed projection/layout')
    end do
    print '(a)','PASS: eleven explicit nested record RESULT projection runtime guard mutations'
contains
    subroutine require(ok,detail)
        logical,intent(in)::ok
        character(*),intent(in)::detail
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',detail
        if(allocated(d%message))write(*,'(a)')d%message
        stop 1
    end subroutine
end program
