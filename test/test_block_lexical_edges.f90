! SPDX-License-Identifier: MIT
program test_block_lexical_edges
    use, intrinsic :: iso_fortran_env, only:int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_runtime, only:execute_program,validate_scalar_session_program,evaluate_constant
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl// &
        'integer::x,a(3)'//nl//'x=1'//nl//'a=2'//nl// &
        'print *,kind(x),size(a),a(1:3:1)'//nl// &
        'outer:block'//nl//'integer::y,b(3)'//nl//'y=9'//nl//'b=7'//nl// &
        'print *,y,b'//nl//'end block outer'//nl//'end program'
    character(*),parameter::shadow='program p'//nl//'implicit none'//nl// &
        'mark:block'//nl//'mark:block'//nl//'exit mark'//nl// &
        'end block mark'//nl//'end block mark'//nl//'end program'
    character(*),parameter::plain='program p'//nl//'implicit none'//nl// &
        'integer::x'//nl//'x=1'//nl//'end program'
    type(program_t)::p,bad,q
    type(diagnostic_t)::d
    type(value_t)::value
    integer::checks=0,i,k,scalar,array,lit,kind_arg,size_arg,section,outer_array,exit_pc,size_root
    d=diagnostic_t()
    call parse_subset(source,p,d)
    call expect(d%code==0,'lexical fixture parses')
    d=diagnostic_t()
    call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'lexical fixture executes')
    size_root=0
    scalar=0;array=0;lit=0;kind_arg=0;size_arg=0;section=0;outer_array=0
    do i=1,p%ns
        if(p%symbols(i)%name=='y')scalar=i
        if(p%symbols(i)%name=='b')array=i
        if(p%symbols(i)%name=='a')outer_array=i
    end do
    do i=1,p%ne
        if(p%expressions(i)%lexical_block==1.and.p%expressions(i)%kind==ex_literal)lit=i
        if(p%expressions(i)%kind==ex_section)section=i
        if(p%expressions(i)%kind/=ex_call)cycle
        if(p%expressions(i)%op=='kind')kind_arg=p%expressions(i)%args(1)
        if(p%expressions(i)%op=='size')then
            size_arg=p%expressions(i)%args(1);size_root=i
        end if
    end do
    call expect(min(scalar,array,lit,kind_arg,size_arg,section,outer_array)>0,'lexical roots located')
    do k=1,8
        bad=p
        select case(k)
        case(1)
            bad%expressions(kind_arg)%symbol=scalar
        case(2)
            bad%expressions(size_arg)%symbol=array
        case(3)
            bad%expressions(section)%stride=lit
        case(4)
            bad%symbols(outer_array)%upper_expr=lit
        case(5)
            bad%symbols(outer_array)%kind_expr=lit
        case(6)
            bad%expressions(section)%length_expr=lit
        case(7)
            deallocate(bad%blocks)
            allocate(bad%blocks(0:p%nb-1))
            bad%blocks(:)=p%blocks(:p%nb)
        case(8)
            bad%expressions(lit)%scope=1
        end select
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=100000_int64)
        call expect(d%code/=0,'runtime rejects forged lexical edge')
    end do
    ! Constant SIZE must check frozen bounds before subtracting them.  These
    ! forged int64 extrema would overflow upper-lower+1 if admitted unchecked.
    d=diagnostic_t()
    call evaluate_constant(p,size_root,value,d)
    call expect(d%code==0,'fixed-array constant SIZE baseline')
    call expect(value%i==3_int64,'fixed-array constant SIZE value')
    do k=1,3
        bad=p
        select case(k)
        case(1);bad%symbols(outer_array)%lower_bound=-huge(0_int64)
        case(2);bad%symbols(outer_array)%upper_bound=huge(0_int64)
        case(3)
            bad%symbols(outer_array)%lower_bound=-huge(0_int64)
            bad%symbols(outer_array)%upper_bound=huge(0_int64)
        end select
        d=diagnostic_t()
        call evaluate_constant(bad,size_root,value,d)
        call expect(d%code/=0,'constant SIZE rejects extreme bounds before extent arithmetic')
    end do
    d=diagnostic_t()
    call parse_subset(shadow,q,d)
    call expect(d%code==0,'shadowed construct names parse')
    d=diagnostic_t()
    call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code==0,'inner same-name EXIT succeeds')
    exit_pc=0
    do i=1,q%nc
        if(q%code(i)%op==op_exit)exit_pc=i
    end do
    call expect(exit_pc>0,'named EXIT located')
    bad=q
    bad%code(exit_pc)%a=bad%blocks(1)%first
    bad%code(exit_pc)%target=bad%blocks(1)%last
    d=diagnostic_t()
    call execute_program(bad,d,max_steps=100000_int64)
    call expect(d%code/=0,'forged outer same-name EXIT rejects')
    d=diagnostic_t()
    call parse_subset(plain,q,d)
    call expect(d%code==0,'plain session fixture parses')
    d=diagnostic_t()
    call validate_scalar_session_program(q,d)
    call expect(d%code==0,'plain session admitted')
    do k=1,3
        bad=q
        select case(k)
        case(1);bad%symbols(1)%lexical_block=1
        case(2);bad%expressions(1)%lexical_block=1
        case(3);bad%code(1)%lexical_block=1
        end select
        d=diagnostic_t()
        call validate_scalar_session_program(bad,d)
        call expect(d%code/=0,'session rejects lexical ID with zero BLOCK count')
    end do
    d=diagnostic_t()
    call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'healthy lexical retry')
    print *,'BLOCK lexical edge checks:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,'mutation=',k
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
