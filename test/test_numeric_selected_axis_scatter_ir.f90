! SPDX-License-Identifier: MIT
program test_numeric_selected_axis_scatter_ir
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source='program p'//nl//'implicit none'//nl// &
        'integer::a(-1:1,2:4),i,v(3)'//nl//'a=0'//nl//'i=-1'//nl//'v=[5,6,7]'//nl// &
        'a(i,[4,2,3])=[maxval(v),minval(v),v(2)]'//nl// &
        'a(i,[4,2,3])=[maxval(v),minval(v),v(2)]'//nl// &
        'if(any(a(-1,:)/=[5,6,7]))error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,pc,pc2,target,target2,rhs,k,scalar,vector,mutation,checks,axis
    checks=0;mutation=0;pc=0;pc2=0
    call parse_subset(source,p,diag)
    call check(diag%code==0,'parse')
    call verify_frontend(source,p,diag)
    call check(diag%code==0,'bind to selected axis')
    call execute_program(p,diag)
    call check(diag%code==0,'run')
    do j=1,p%nc
        if(p%code(j)%op/=op_assign.or.p%code(j)%c<=0)cycle
        if(p%expressions(p%code(j)%c)%kind/=ex_gather_rows)cycle
        if(pc==0)then
            pc=j
        else
            pc2=j
        end if
    end do
    call check(min(pc,pc2)>0,'two source occurrences')
    target=p%code(pc)%c;target2=p%code(pc2)%c;rhs=p%code(pc)%a
    scalar=p%expressions(target)%left;vector=p%expressions(target)%left2
    k=p%expressions(rhs)%args(1)
    call check(valid_numeric_selected_axis_scatter(p,p%code(pc),axis),'shared proof')
    call check(axis==2,'selected second axis')
    do mutation=1,16
        bad=p
        select case(mutation)
        case(1);bad%expressions(target)%triplet(1)=.true.
        case(2);bad%expressions(target)%rank=2
        case(3);bad%expressions(target)%right2=scalar
        case(4);bad%expressions(target)%left=vector
        case(5);bad%expressions(rhs)%rank=0
        case(6);bad%expressions(k)%kind=ex_user_call
        case(7);bad%expressions(k)%op='sum'
        case(8);bad%expressions(k)%generic_id=1
        case(9);bad%expressions(k)%args=[scalar]
        case(10);bad%expressions(k)%args=[rhs]
        case(11);bad%symbols(p%code(pc)%symbol)%is_target=.true.
        case(12);bad%code(pc)%err_target=1
        case(13);bad%expressions(target2)%left=scalar
        case(14);bad%expressions(target2)%left2=vector
        case(15);bad%code(pc2)%a=rhs
        case(16);bad%code(pc2)%c=target
        end select
        diag=diagnostic_t()
        call verify_frontend(source,bad,diag)
        call check(diag%code/=0,'adapter rejects metadata or prior occurrence')
        if(mutation<=12)then
            call check(.not.valid_numeric_selected_axis_scatter(bad,bad%code(pc)),'shared structural proof')
            diag=diagnostic_t()
            call execute_program(bad,diag)
            call check(diag%code/=0,'runtime rejects forged target, result or effects')
        end if
    end do
    print '(a,i0)','PASS: selected numeric axis checks: ',checks
contains
    subroutine check(ok,msg)
        logical,intent(in)::ok
        character(*),intent(in)::msg
        checks=checks+1
        if(ok)return
        print *,msg,mutation
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
