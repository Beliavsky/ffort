! SPDX-License-Identifier: MIT
program test_nested_date_view_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module d'//nl// &
        'implicit none'//nl//'type::leaf'//nl//'integer::n=0'//nl//'end type'//nl// &
        'type::day'//nl//'type(leaf)::val'//nl//'end type'//nl// &
        'type::row'//nl//'type(day),allocatable::rows(:)'//nl//'end type'//nl// &
        'type::book'//nl//'type(row),allocatable::pages(:)'//nl//'end type'//nl// &
        'contains'//nl//'subroutine view(a,b)'//nl//'type(book),intent(in),target::a,b'//nl// &
        'type(day),pointer::z(:)'//nl//'integer::i,j,n'//nl//'i=1'//nl//'j=1'//nl// &
        'z=>a%pages(i)%rows'//nl//'n=size(z)'//nl//'call consume(z(i))'//nl//'end subroutine'//nl// &
        'subroutine consume(v)'//nl//'type(day),intent(in)::v'//nl// &
        'print *,77'//nl//'end subroutine'//nl// &
        'end module'//nl//'program demo'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,j,pc,other,other_index,view_actual,view_dummy,root,outer,index,size_ref
    i=0;pc=0;other=0;other_index=0;view_actual=0;view_dummy=0;size_ref=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(valid_readonly_owned_view_association(p,p%code(j)))pc=j
        if(p%code(j)%op/=op_call)cycle
        if(size(p%code(j)%items)/=1)cycle
        view_dummy=p%procedures(p%code(j)%symbol)%args(1)
        view_actual=p%code(j)%items(1)
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='b')other=j
        if(p%symbols(j)%name=='j')other_index=j
    end do
    do j=1,p%ne
        if(valid_readonly_owned_view_ref(p,j))size_ref=j
    end do
    call expect(min(pc,other,other_index,view_actual,view_dummy,size_ref)>0,'source identities')
    root=p%code(pc)%a
    outer=p%expressions(p%expressions(p%expressions(root)%left)%left)%left
    index=p%expressions(p%expressions(root)%left)%right
    call expect(min(root,outer,index)>0,'association chain identities')
    do i=1,7
        bad=p
        select case(i)
        case(1);bad%expressions(outer)%symbol=other
        case(2);bad%expressions(index)%symbol=other_index
        case(3);bad%expressions(root)%column=bad%expressions(root)%column+1
        case(4);bad%code(pc)%column=bad%code(pc)%column+1
        case(5);bad%expressions(view_actual)%column=bad%expressions(view_actual)%column+1
        case(6);bad%expressions(p%expressions(view_actual)%left)%symbol=other_index
        case(7);bad%expressions(size_ref)%column=bad%expressions(size_ref)%column+1
        end select
        if(i<=4)then
            call expect(valid_readonly_owned_view_association(bad,bad%code(pc)), &
                'forged association remains structurally eligible')
        else if(i<=6)then
            call expect(valid_readonly_owned_view_scalar_actual(bad,view_actual,view_dummy,p%expressions(view_actual)%scope), &
                'forged scalar remains structurally eligible')
        else
            call expect(valid_readonly_owned_view_ref(bad,size_ref),'forged SIZE remains structurally eligible')
        end if
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects alternate source occurrence or identity')
    end do
    print '(a)','PASS: seven exact read-only record view source occurrence/identity mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',i,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
