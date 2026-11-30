! SPDX-License-Identifier: MIT
program test_flat_record_wrapper_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module d'//nl//'implicit none'//nl// &
        'type item'//nl//'real(8)::weight=0.0_8'//nl// &
        'integer::month=7'//nl//'end type'//nl// &
        'type owner'//nl//'type(item),allocatable::items(:)'//nl// &
        'end type'//nl//'contains'//nl// &
        'subroutine read_owner(a,b)'//nl//'type(owner),intent(in)::a,b'//nl// &
        'if(allocated(a%items))then'//nl//'call forward(a%items,b%items)'//nl// &
        'end if'//nl//'end subroutine'//nl// &
        'subroutine forward(v,w)'//nl//'type(item),intent(in)::v(:),w(:)'//nl// &
        'call read_rows(v)'//nl//'end subroutine'//nl// &
        'subroutine read_rows(v)'//nl//'type(item),intent(in)::v(:)'//nl// &
        'integer::i,j'//nl//'i=1'//nl//'j=2'//nl//'print "(i0)",v(i)%month'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl// &
        'use d, only: owner,read_owner'//nl//'implicit none'//nl//'type(owner)::p,q'//nl// &
        'allocate(p%items(2),q%items(2))'//nl//'call read_owner(p,q)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::k,j,components_pc,outer_pc,forward_pc,read_root,selector,outer_ref,component_ref,component_base
    integer::outer_dummy,component_dummy,forward_dummy,forward_ref,wrong_owner,wrong_base,wrong_selector,wrong_forward
    k=0;components_pc=0;outer_pc=0;forward_pc=0;read_root=0
    wrong_owner=0;wrong_base=0;wrong_selector=0;wrong_forward=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(p%code(j)%op==op_print)read_root=p%code(j)%items(1)
        if(p%code(j)%op/=op_call)cycle
        select case(trim(p%procedures(p%code(j)%symbol)%name))
        case('read_owner');outer_pc=j
        case('forward');components_pc=j
        case('read_rows');forward_pc=j
        end select
    end do
    call expect(min(outer_pc,components_pc,forward_pc,read_root)>0,'whole owner, component and vector forwarding calls')
    outer_ref=p%code(outer_pc)%items(1)
    wrong_owner=p%expressions(p%code(outer_pc)%items(2))%symbol
    outer_dummy=p%procedures(p%code(outer_pc)%symbol)%args(1)
    component_ref=p%code(components_pc)%items(1)
    component_base=p%expressions(component_ref)%left
    wrong_base=p%expressions(p%expressions(p%code(components_pc)%items(2))%left)%symbol
    component_dummy=p%procedures(p%code(components_pc)%symbol)%args(1)
    forward_ref=p%code(forward_pc)%items(1)
    forward_dummy=p%procedures(p%code(forward_pc)%symbol)%args(1)
    selector=p%expressions(p%expressions(read_root)%left)%left
    do j=1,p%ns
        if(p%symbols(j)%name=='j')wrong_selector=j
        if(p%symbols(j)%name=='w')wrong_forward=j
    end do
    call expect(min(wrong_owner,wrong_base,wrong_selector,wrong_forward,selector)>0,'alternate source identities')
    do k=1,13
        bad=p
        select case(k)
        case(1);bad%expressions(outer_ref)%symbol=wrong_owner
        case(2);bad%expressions(outer_ref)%column=bad%expressions(outer_ref)%column+1
        case(3);bad%expressions(component_base)%symbol=wrong_base
        case(4);bad%expressions(component_ref)%column=bad%expressions(component_ref)%column+1
        case(5);bad%expressions(selector)%symbol=wrong_selector
        case(6);bad%expressions(forward_ref)%symbol=wrong_forward
        case(7);bad%expressions(forward_ref)%column=bad%expressions(forward_ref)%column+1
        case(8);bad%symbols(p%expressions(component_base)%symbol)%is_target=.true.
        case(9);bad%symbols(p%expressions(component_base)%symbol)%scope=0
        case(10);bad%symbols(component_dummy)%is_optional=.true.
        case(11);bad%symbols(component_dummy)%dummy_intent=3
        case(12);bad%expressions(component_ref)%symbol=2
        case(13);bad%expressions(component_ref)%typ=bad%expressions(component_base)%typ
        end select
        select case(k)
        case(1:2)
            call expect(valid_mixed_packed_outer_actual(bad,outer_ref,outer_dummy,0),'whole owner still structurally valid')
        case(3:4)
            call expect(valid_assumed_shape_record_actual(bad,component_ref,component_dummy,p%code(components_pc)%scope), &
                'component still structurally valid')
        case(6:7)
            call expect(valid_assumed_shape_record_actual(bad,forward_ref,forward_dummy,p%code(forward_pc)%scope), &
                'forwarded array still structurally valid')
        case(8:13)
            call expect(.not.valid_assumed_shape_record_actual(bad,component_ref,component_dummy, &
                p%code(components_pc)%scope),'malformed flat wrapper metadata rejected by shared proof')
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects alternate source occurrence or identity')
    end do
    print '(a)','PASS: thirteen readonly flat-wrapper source and metadata guards'
contains
    subroutine expect(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',k,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
