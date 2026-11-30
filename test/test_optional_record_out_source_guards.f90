! SPDX-License-Identifier: MIT
program test_optional_record_out_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module d'//nl// &
        'implicit none'//nl//'type::stats'//nl//'integer::tag=17'//nl//'real(8)::v'//nl//'end type'//nl// &
        'contains'//nl//'subroutine fill(a,b,x,y)'//nl// &
        'type(stats),optional,intent(out)::a,b,x(:),y(:)'//nl// &
        'type(stats)::tmp'//nl//'integer::i,j'//nl//'i=1'//nl//'j=2'//nl// &
        'tmp%v=3.0_8'//nl//'if(present(a)) a%v=tmp%v'//nl//'if(present(x)) x(i)=tmp'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use d, only: fill, stats'//nl// &
        'implicit none'//nl//'type(stats)::p,q,rows(2),other(2)'//nl//'call fill(a=p,x=rows)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,j,call_pc,assign_pc,scalar_actual,array_actual,scalar_formal,array_formal
    integer::wrong_scalar,wrong_array,wrong_guard_scalar,wrong_guard_array,wrong_index,guard_scalar,guard_array
    i=0;call_pc=0;assign_pc=0;wrong_scalar=0;wrong_array=0;guard_scalar=0;guard_array=0
    wrong_guard_scalar=0;wrong_guard_array=0;wrong_index=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(p%code(j)%op==op_call)call_pc=j
        if(valid_local_flat_record_element_assignment(p,p%code(j)))assign_pc=j
    end do
    call expect(min(call_pc,assign_pc)>0,'exact source CALL and indexed assignment')
    scalar_actual=p%code(call_pc)%items(1)
    array_actual=p%code(call_pc)%items(3)
    scalar_formal=p%procedures(p%code(call_pc)%symbol)%args(1)
    array_formal=p%procedures(p%code(call_pc)%symbol)%args(3)
    do j=1,p%ns
        select case(trim(p%symbols(j)%name))
        case('q');wrong_scalar=j
        case('other');wrong_array=j
        case('b');wrong_guard_scalar=j
        case('y');wrong_guard_array=j
        case('j');wrong_index=j
        end select
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_call.or.p%expressions(j)%op/='present')cycle
        if(p%expressions(p%expressions(j)%args(1))%symbol==scalar_formal)guard_scalar=p%expressions(j)%args(1)
        if(p%expressions(p%expressions(j)%args(1))%symbol==array_formal)guard_array=p%expressions(j)%args(1)
    end do
    call expect(min(scalar_actual,array_actual,wrong_scalar,wrong_array,wrong_guard_scalar,wrong_guard_array, &
        wrong_index,guard_scalar,guard_array)>0,'matching alternate source symbols and roots')
    do i=1,7
        bad=p
        select case(i)
        case(1);bad%expressions(scalar_actual)%symbol=wrong_scalar
        case(2);bad%expressions(array_actual)%symbol=wrong_array
        case(3);bad%expressions(array_actual)%column=bad%expressions(array_actual)%column+1
        case(4);bad%expressions(guard_scalar)%symbol=wrong_guard_scalar
        case(5);bad%expressions(guard_array)%symbol=wrong_guard_array
        case(6);bad%expressions(bad%code(assign_pc)%b)%symbol=wrong_index
        case(7);bad%expressions(guard_array)%column=bad%expressions(guard_array)%column+1
        end select
        select case(i)
        case(1);call expect(valid_optional_flat_record_out_actual(bad,scalar_actual,scalar_formal,0), &
            'different scalar still structurally valid')
        case(2,3);call expect(valid_optional_flat_record_out_actual(bad,array_actual,array_formal,0), &
            'different array actual area still structurally valid')
        case(4);call expect(valid_optional_flat_record_out_dummy(bad,wrong_guard_scalar), 'alternate scalar formal valid')
        case(5,7);call expect(valid_optional_flat_record_out_dummy(bad,wrong_guard_array), 'alternate array formal valid')
        case(6);call expect(valid_local_flat_record_element_assignment(bad,bad%code(assign_pc)), 'alternate selector valid')
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects alternate source occurrence or identity')
    end do
    print '(a)','PASS: seven exact optional record OUT source occurrence/identity mutations'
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
