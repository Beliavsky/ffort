! SPDX-License-Identifier: MIT
program test_default_list_record_output_ir
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source='module m'//nl// &
        'type point'//nl//'integer::first'//nl//'integer::last=4'//nl//'end type'//nl// &
        'end module'//nl//'program p'//nl//'use m,only:point'//nl// &
        'implicit none'//nl//'type(point)::x'//nl//'integer::u'//nl//'u=6'//nl//'x=point(3)'//nl// &
        'print *,x,point(2)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,pc,variable,ctor,t,mutation,checks,unit_expr
    checks=0;mutation=0;pc=0;unit_expr=0
    call parse_subset(source,p,diag)
    call check(diag%code==0,'parse exact record output')
    call verify_frontend(source,p,diag)
    call check(diag%code==0,'source association')
    do j=1,p%nc
        if(p%code(j)%op==op_print)pc=j
        if(p%code(j)%op==op_assign.and.p%code(j)%symbol>0)then
            if(p%symbols(p%code(j)%symbol)%name=='u')unit_expr=p%code(j)%a
        end if
    end do
    call check(pc>0.and.unit_expr>0,'find print and unit roots')
    variable=p%code(pc)%items(1);ctor=p%code(pc)%items(2);t=p%expressions(ctor)%typ-ty_derived_base
    call check(default_list_record_width(p,p%code(pc),variable)==2,'whole variable width')
    call check(default_list_record_width(p,p%code(pc),ctor)==2,'constructor width')
    call execute_program(p,diag)
    call check(diag%code==0,'staged runtime list transfer')
    do mutation=1,16
        bad=p
        select case(mutation)
        case(1);bad%code(pc)%format='(i0)'
        case(2);bad%code(pc)%a=unit_expr
        case(3);bad%code(pc)%advance_mode=1
        case(4);bad%code(pc)%err_target=1
        case(5);bad%code(pc)%c=unit_expr
        case(6);bad%expressions(variable)%rank=1
        case(7);bad%expressions(ctor)%real_kind=8
        case(8);bad%expressions(ctor)%extent=3
        case(9);bad%derived_types(t)%write_binding='stale'
        case(10);bad%derived_types(t)%write_line=23
        case(11);bad%derived_types(t)%component_allocatable(1)=.true.
        case(12);bad%derived_types(t)%component_ranks(2)=1
        case(13);bad%derived_types(t)%component_deferred_character(1)=.true.
        case(14);bad%derived_types(t)%component_kinds(1)=3
        case(15);bad%derived_types(t)%component_types(1)=ty_derived_base+t
        case(16);bad%derived_types(t)%ncomponents=17
        end select
        call check(.not.valid_default_list_record_items(bad,bad%code(pc)),'schema guard fails closed')
        ! The generic declaration verifier and frame initializer own more
        ! extreme forged type-table mutations. Exercise exact statement/IR
        ! guards independently without asking those older paths to load one.
        if(mutation<=10)then
            diag=diagnostic_t()
            call verify_frontend(source,bad,diag)
            call check(diag%code/=0,'adapter rejects malformed lane')
            diag=diagnostic_t()
            call execute_program(bad,diag)
            call check(diag%code/=0,'runtime rejects malformed lane')
        end if
    end do
    print '(a,i0)','PASS: default list record output IR checks: ',checks
contains
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,mutation
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
