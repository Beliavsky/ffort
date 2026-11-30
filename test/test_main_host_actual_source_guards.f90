program test_main_host_actual_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_ir, only: program_t, diagnostic_t, op_call, valid_main_host_writable_call
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source=&
        'module m'//nl// &
        'contains'//nl// &
        'subroutine compute(input,weight,flag,output,ierr)'//nl// &
        'real(8),intent(in)::input(:),weight'//nl// &
        'logical,intent(in)::flag'//nl// &
        'real(8),intent(out)::output(:)'//nl// &
        'integer,intent(out)::ierr'//nl// &
        'output=input*weight'//nl// &
        'ierr=0'//nl// &
        'if(flag)ierr=1'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use m, only: compute'//nl// &
        'implicit none'//nl// &
        'real(8)::x(3),y(-1:1),z(-1:1),w=1.0_8,q=9.0_8'//nl// &
        'integer::status,other_status'//nl// &
        'x=[1.0_8,2.0_8,3.0_8]'//nl// &
        'call forward(.true.)'//nl// &
        'print *, y,status'//nl// &
        'contains'//nl// &
        'subroutine forward(f)'//nl// &
        'logical,intent(in)::f'//nl// &
        'call compute(input=x,weight=w,flag=f,output=y,ierr=status)'//nl// &
        'end subroutine'//nl// &
        'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,pc,a,z,q,status
    i=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'healthy parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'healthy adapter')
    pc=0;z=0;q=0;status=0
    do i=1,p%nc
        if(valid_main_host_writable_call(p,p%code(i)))pc=i
    end do
    do i=1,p%ns
        select case(p%symbols(i)%name)
        case('z');z=i
        case('q');q=i
        case('other_status');status=i
        end select
    end do
    call expect(pc>0.and.z>0.and.q>0.and.status>0,'exact lane and alternate symbols')
    do i=1,5
        bad=p
        select case(i)
        case(1)
            a=bad%code(pc)%items(4);bad%expressions(a)%symbol=z
        case(2)
            a=bad%code(pc)%items(5);bad%expressions(a)%symbol=status
        case(3)
            a=bad%code(pc)%items(2);bad%expressions(a)%symbol=q
        case(4)
            a=bad%code(pc)%items(4);bad%expressions(a)%column=bad%expressions(a)%column+1
        case(5)
            a=bad%code(pc)%items(2);bad%expressions(a)%column=bad%expressions(a)%column+1
        end select
        call expect(valid_main_host_writable_call(bad,bad%code(pc)),'alternate structurally valid')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'alternate binding or occurrence rejected by independent adapter')
    end do
    print '(a)', 'PASS: exact MAIN-host writable CALL and five independent source mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',i,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
