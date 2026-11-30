! SPDX-License-Identifier: MIT
program test_mixed_character_owner_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module d'//nl// &
        'implicit none'//nl//'type item'//nl//'real(8)::weight=0.0_8'//nl// &
        'character(len=4)::label="ab",code="xy"'//nl//'end type'//nl// &
        'type owner'//nl//'type(item),allocatable::items(:)'//nl//'end type'//nl// &
        'end module'//nl//'program demo'//nl//'use d, only: owner'//nl// &
        'implicit none'//nl//'type(owner)::a,b'//nl//'integer::i,j'//nl// &
        'allocate(a%items(2),b%items(2))'//nl//'i=1'//nl//'j=2'//nl// &
        'a%items(i)%label="z"'//nl//'print "(a)",a%items(i)%label'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::k,j,pc,write_root,read_root,owner,selector,element,wrong_owner,wrong_selector,field
    k=0;pc=0;read_root=0;wrong_owner=0;wrong_selector=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(p%code(j)%op==op_assign_record_component_field)pc=j
        if(p%code(j)%op==op_print)read_root=p%code(j)%items(1)
    end do
    call expect(min(pc,read_root)>0,'exact field store and printed root')
    write_root=p%code(pc)%b
    element=p%expressions(read_root)%left
    owner=p%expressions(p%expressions(element)%left)%left
    selector=p%expressions(element)%right
    do j=1,p%ns
        if(p%symbols(j)%name=='b')wrong_owner=j
        if(p%symbols(j)%name=='j')wrong_selector=j
    end do
    call expect(min(write_root,owner,selector,wrong_owner,wrong_selector)>0,'qualified owners and selectors')
    do k=1,7
        bad=p
        field=read_root
        select case(k)
        case(1);bad%expressions(owner)%symbol=wrong_owner
        case(2);bad%expressions(selector)%symbol=wrong_selector
        case(3);bad%expressions(read_root)%symbol=3 ! Equal-width but different fixed CHARACTER slot.
        case(4);bad%expressions(read_root)%column=bad%expressions(read_root)%column+1
        case(5);bad%expressions(read_root)%character_len=3       ! Invalid metadata.
        case(6)
            bad%expressions(write_root)%symbol=3
            field=write_root
        case(7)
            bad%expressions(write_root)%column=bad%expressions(write_root)%column+1
            field=write_root
        end select
        if(k==5)then
            call expect(.not.valid_record_component_field(bad,field),'wrong width must fail metadata proof')
        else
            call expect(valid_record_component_field(bad,field),'altered occurrence remains valid IR')
        end if
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects alternate source occurrence or identity')
    end do
    print '(a)','PASS: seven exact mixed CHARACTER record source/metadata mutations'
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
