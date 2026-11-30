! SPDX-License-Identifier: MIT
program test_dynamic_internal_format
    use,intrinsic::iso_fortran_env,only:int64
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source='program p'//nl// &
        'character(20)::dst,fmt'//nl//'fmt="I0"'//nl// &
        'write(dst,fmt="("//trim(fmt)//")")7'//nl// &
        'if(trim(dst)/="7") error stop 1'//nl//'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    type(expr_t),allocatable::nodes(:)
    integer::checks=0,j,k,pc,root,tr,leaf,last
    call parse_subset(source,p,d);call check(d%code==0,'parse dynamic format')
    call verify_frontend(source,p,d);call check(d%code==0,'producer dual AST binding')
    call execute_program(p,d);call check(d%code==0,'production runtime')
    pc=0;tr=0;leaf=0
    do j=1,p%nc
        if(p%code(j)%op==op_write_internal)pc=j
    end do
    root=p%code(pc)%format_expr
    do j=1,root
        if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='trim')tr=j
        if(p%expressions(j)%kind==ex_literal.and.p%expressions(j)%typ==ty_character)leaf=j
    end do
    call check(valid_internal_format(p,root,0),'public bounded tree admission')
    do k=1,34
        q=p
        associate(x=>q%expressions(root))
        select case(k)
        case(1);x%rank=1
        case(2);x%real_kind=8
        case(3);x%typ=ty_integer
        case(4);x%extent=1
        case(5);x%dims=1
        case(6);x%scope=1
        case(7);x%symbol=1
        case(8);x%op='+'
        case(9);x%left=root
        case(10);x%right=p%ne+1
        case(11);x%left=0
        case(12);x%character_len=1
        case(13);x%character_len=65537
        case(14);x%length_expr=1
        case(15);x%left2=1
        case(16);x%stride=1
        case(17);x%third=1
        case(18);x%intrinsic_mask=1
        case(19);x%generic_id=1
        case(20);x%bound_type=1
        case(21);x%constructor_owner=1
        case(22);x%constructor_kind_expr=1
        case(23);x%value%tag=ty_character
        case(24);x%value%s='hidden'
        case(25);x%value%i=1
        case(26);allocate(x%args(0))
        case(27);x%triplet(2)=.true.
        case(28);q%expressions(tr)%args=[root]
        case(29);q%expressions(tr)%args=[0]
        case(30);q%expressions(tr)%args=[p%ne+1]
        case(31);q%expressions(tr)%op='adjustl'
        case(32);q%expressions(tr)%character_len=0
        case(33);q%expressions(tr)%args=[q%expressions(tr)%args(1),q%expressions(tr)%args(1)]
        case(34);q%expressions(leaf)%character_len=65537;q%expressions(leaf)%value%s=repeat('x',65537)
        end select
        end associate
        call check(.not.valid_internal_format(q,root,0),'malformed tree rejected')
        d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed format')
        d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects malformed format')
    end do
    do k=1,2
        q=p;allocate(nodes(p%ne+40));nodes(:p%ne)=p%expressions(:p%ne)
        call move_alloc(nodes,q%expressions);last=tr
        do j=1,merge(33,9,k==1)
            q%ne=q%ne+1
            q%expressions(q%ne)=expr_t(kind=ex_binary,typ=ty_character,op='//',left=last, &
                right=merge(tr,last,k==1),character_len=-1)
            last=q%ne
        end do
        call check(.not.valid_internal_format(q,last,0),'depth/expanded DAG visit bound')
    end do
    print *,checks,' dynamic internal format production checks passed'
contains
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label,k
            if(allocated(d%message))print *,d%message
            stop 1
        end if
    end subroutine
end program
