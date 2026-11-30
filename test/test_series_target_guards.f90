! SPDX-License-Identifier: MIT
program test_series_target_guards
    use iso_fortran_env,only:error_unit
    use fi_ir,only:program_t,diagnostic_t,op_pointer_assign,ex_variable
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('x')
    character(*),parameter::source=&
        'module m'//nl// &
        'implicit none'//nl// &
        'type :: item'//nl// &
        '   character(len=20) :: name'//nl// &
        '   real(8),allocatable :: xx(:)'//nl// &
        '   logical,allocatable :: good(:)'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'elemental integer function num_obs(t) result(n)'//nl// &
        '   type(item),intent(in) :: t'//nl// &
        '   if (allocated(t%xx)) then'//nl// &
        '      n=size(t%xx,1)'//nl// &
        '   else'//nl// &
        '      n=-1'//nl// &
        '   end if'//nl// &
        'end function'//nl// &
        'elemental logical function has_data(t) result(tf)'//nl// &
        '   type(item),intent(in) :: t'//nl// &
        '   tf=allocated(t%xx).and.allocated(t%good)'//nl// &
        'end function'//nl// &
        'subroutine inspect(items)'//nl// &
        '   type(item),intent(in),target :: items(:)'//nl// &
        '   type(item),pointer :: p'//nl// &
        '   integer :: i'//nl// &
        '   do i=1,size(items)'//nl// &
        '      p=>items(i)'//nl// &
        '      p=>items(i)'//nl// &
        '      if (has_data(p)) then'//nl// &
        '         print ''(a,1x,i0,1x,f4.1,1x,l1)'',trim(p%name),num_obs(p),p%xx(-1),p%good(0)'//nl// &
        '      else'//nl// &
        '         print ''(a,1x,i0)'',trim(p%name),num_obs(p)'//nl// &
        '      end if'//nl// &
        '   end do'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use m,only:item,inspect'//nl// &
        'implicit none'//nl// &
        'type(item),allocatable :: a(:)'//nl// &
        'type(item) :: v'//nl// &
        'allocate(a(-2:-1))'//nl// &
        'v%name=''first'''//nl// &
        'allocate(v%xx(-1:0),v%good(0:1))'//nl// &
        'v%xx=5.0_8'//nl// &
        'v%good=.true.'//nl// &
        'a(-2)=v'//nl// &
        'deallocate(v%xx)'//nl// &
        'deallocate(v%good)'//nl// &
        'v%name=''second'''//nl// &
        'a(-1)=v'//nl// &
        'call inspect(a)'//nl// &
        'deallocate(a)'//nl// &
        'allocate(a(2:1))'//nl// &
        'call inspect(a)'//nl// &
        'print ''(a)'',''PASS'''//nl// &
        'end program'//nl
    type(program_t)::valid,bad
    type(diagnostic_t)::d
    integer::i,j,p1,p2,x1,x2
    call parse_subset(source,valid,d)
    call need(d%code==0,'parser')
    call verify_frontend(source,valid,d)
    call need(d%code==0,'frontend')
    p1=0;p2=0
    do i=1,valid%nc
        if(valid%code(i)%op/=op_pointer_assign)cycle
        if(p1==0)then
            p1=i
        else
            p2=i
        end if
    end do
    call need(p1/=0.and.p2/=0,'two exact source assignments')
    x1=valid%code(p1)%a;x2=valid%code(p2)%a
    bad=valid
    bad%expressions(x2)%left=bad%expressions(x1)%left
    call verify_frontend(source,bad,d)
    call need(d%code/=0,'cannot borrow index from another source occurrence')
    bad=valid
    bad%expressions(x2)%line=bad%expressions(x1)%line
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call need(d%code/=0,'cannot borrow owner from another source occurrence')
    bad=valid
    bad%expressions(x1)%left=x1
    d=diagnostic_t()
    call execute_program(bad,d)
    call need(d%code/=0,'reject cyclic selector at direct runtime ingress')
    bad=valid
    bad%code(p1)%scope=0
    d=diagnostic_t()
    call execute_program(bad,d)
    call need(d%code/=0,'reject forged invoking scope before accessing array')
    print '(a)','PASS: 2 source and 2 direct runtime guard mutations'
contains
    subroutine need(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(a)')what
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end program
