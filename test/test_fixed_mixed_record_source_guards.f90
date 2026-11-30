! SPDX-License-Identifier: MIT
program test_fixed_mixed_record_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type item'//nl//'real::weight=0.0,meanval=0.0'//nl//'character(5)::label="ok"'//nl// &
        'end type'//nl//'contains'//nl// &
        'subroutine observe(q)'//nl//'type(item),intent(in)::q(:)'//nl// &
        'print *,size(q)'//nl//'end subroutine'//nl// &
        'subroutine probe(n)'//nl//'integer,intent(in)::n'//nl// &
        'type(item)::staged(-2:n),shadow(n)'//nl// &
        'staged(-2)=item(1.0,1.0)'//nl//'call observe(staged)'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:item,probe,observe'//nl//'implicit none'//nl// &
        'type(item)::owned(-1:2),spare(2),row,other'//nl// &
        'owned(-1)=item(5.0,5.0)'//nl//'owned(0)=row'//nl// &
        'call observe(owned)'//nl//'call probe(1)'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,i,owned,spare,staged,shadow,other,ctor_pc,copy_pc,c,slot1,slot2
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser admits fixed and automatic record vectors')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently agrees on declarations and assignments')
    owned=0;spare=0;staged=0;shadow=0;other=0
    do i=1,p%ns
        select case(p%symbols(i)%name)
        case('owned');owned=i
        case('spare');spare=i
        case('staged');staged=i
        case('shadow');shadow=i
        case('other');other=i
        end select
    end do
    call expect(min(owned,spare,staged,shadow,other)>0,'all declared bindings present')
    ctor_pc=0;copy_pc=0
    do i=1,p%nc
        if(.not.valid_mixed_record_vector_element_assignment(p,p%code(i)))cycle
        if(p%code(i)%symbol/=owned)cycle
        select case(p%expressions(p%code(i)%a)%kind)
        case(ex_record);ctor_pc=i
        case(ex_variable);copy_pc=i
        end select
    end do
    call expect(min(ctor_pc,copy_pc)>0,'both exact indexed assignment forms present')
    c=p%code(ctor_pc)%a
    slot1=p%expressions(c)%args(1);slot2=p%expressions(c)%args(2)
    call expect(slot1>0.and.slot2>0.and.slot1/=slot2,'two distinct same-valued constructor slots')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%symbols(owned)%upper_expr=bad%symbols(spare)%upper_expr
        case(2)
            bad%symbols(staged)%upper_expr=bad%symbols(shadow)%upper_expr
        case(3)
            bad%expressions(c)%args(2)=slot1
        case(4)
            bad%expressions(bad%code(copy_pc)%a)%symbol=other
        case(5)
            bad%expressions(c)%column=bad%expressions(c)%column+1
        case(6)
            bad%code(ctor_pc)%column=bad%code(ctor_pc)%column+1
        case(7)
            bad%symbols(owned)%upper_bound=bad%symbols(owned)%upper_bound+1
        end select
        if(trial==1)call expect(valid_local_fixed_mixed_record_vector(bad,owned,0),'same shape cached bound stays structurally valid')
        if(trial==2)call expect(valid_local_fixed_mixed_record_vector(bad,staged,bad%symbols(staged)%scope), &
                               'same required scalar bound stays structurally valid')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'forged bound, field source or occurrence rejected')
    end do
    print '(a)','PASS: seven fixed/automatic mixed record source guard mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
