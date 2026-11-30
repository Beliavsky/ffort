! SPDX-License-Identifier: MIT
program test_intrinsic_owning_actual_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module d'//nl// &
        'implicit none'//nl//'type::t'//nl//'integer::val=7'//nl// &
        'real(8),allocatable::coeff(:),other_coeff(:)'//nl// &
        'end type'//nl//'contains'//nl// &
        'subroutine slots(x,y)'//nl//'type(t),intent(in)::x(:),y(:)'//nl// &
        'integer::i,j'//nl//'i=1'//nl//'j=1'//nl// &
        'call get(x(i))'//nl// &
        'if(allocated(x(i)%coeff)) print *,size(x(i)%coeff)'//nl// &
        'end subroutine'//nl// &
        'subroutine get(one)'//nl//'type(t),intent(in)::one'//nl// &
        'print *,one%val'//nl//'end subroutine'//nl// &
        'end module'//nl//'program demo'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,j,scalar_root,component_root,other_array,other_index,selected,dummy
    i=0;scalar_root=0;component_root=0;other_array=0;other_index=0;dummy=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(p%code(j)%op/=op_call)cycle
        if(size(p%code(j)%items)/=1)cycle
        selected=p%code(j)%items(1)
        if(.not.valid_intrinsic_owning_array_element(p,selected))cycle
        dummy=p%procedures(p%code(j)%symbol)%args(1)
        scalar_root=selected
    end do
    do j=1,p%ne
        if(valid_intrinsic_owning_component_array(p,j))component_root=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='y')other_array=j
        if(p%symbols(j)%name=='j')other_index=j
    end do
    call expect(min(scalar_root,component_root,other_array,other_index,dummy)>0,'source identities')
    do i=1,5
        bad=p
        select case(i)
        case(1);bad%expressions(scalar_root)%symbol=other_array
        case(2);bad%expressions(p%expressions(scalar_root)%left)%symbol=other_index
        case(3);bad%expressions(scalar_root)%column=bad%expressions(scalar_root)%column+1
        case(4);bad%expressions(component_root)%symbol=3
        case(5);bad%expressions(component_root)%column=bad%expressions(component_root)%column+1
        end select
        if(i<4)then
            call expect(valid_intrinsic_owning_scalar_actual(bad,scalar_root,dummy,p%expressions(scalar_root)%scope), &
                'forged scalar still structurally eligible')
        else
            call expect(valid_intrinsic_owning_component_array(bad,component_root),'forged component still structurally eligible')
        end if
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects alternate occurrence or identity')
    end do
    print '(a)','PASS: five independent owning record source occurrence/identity mutations'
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
