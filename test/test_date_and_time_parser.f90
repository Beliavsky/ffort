! SPDX-License-Identifier: MIT
program test_date_and_time_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='character(10)::d,t,z'//nl//'integer::v(8)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,i,k
 call accepted('program p'//nl//'call date_and_time'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_date_and_time,'opcode')
 call check(size(p%code(k)%items)==4.and.all(p%code(k)%items==0),'omitted slots')
 call accepted('program p'//nl//'call date_and_time()'//nl//'end program')
 call accepted('program p'//nl//'character(0)::d'//nl//'character(2)::t,z'//nl// &
  'call date_and_time(d,t,z)'//nl//'end program')
 call accepted('program p'//nl//decl//'call date_and_time(d,t,z,v)'//nl//'end program')
 call accepted('program p'//nl//decl//'call date_and_time(values=v,zone=z,date=d,time=t)'//nl//'end program')
 call accepted('program p'//nl//'integer(8)::v(9)'//nl//'call date_and_time(values=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(date=d,date=t)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(date=d,t)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(bad=d)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(d,t,z,v,d)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(d,d,z,v)'//nl//'end program')
 call rejected('program p'//nl//'integer::v(7)'//nl//'call date_and_time(values=v)'//nl//'end program')
 call rejected('program p'//nl//'integer::v(2,4)'//nl//'call date_and_time(values=v)'//nl//'end program')
 call rejected('program p'//nl//'real::v(8)'//nl//'call date_and_time(values=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(date=1)'//nl//'end program')
 call rejected('program p'//nl//decl//'call date_and_time(date=(d))'//nl//'end program')
 call rejected('program p'//nl//'character(8),parameter::d="12345678"'//nl// &
  'call date_and_time(date=d)'//nl//'end program')
 call rejected('program p'//nl//'character(10)::date_and_time'//nl//'call date_and_time()'//nl//'end program')
 call accepted('program p'//nl//'call date_and_time(1)'//nl//'contains'//nl// &
  'subroutine date_and_time(x)'//nl//'integer,intent(in)::x'//nl//'end subroutine'//nl//'end program')
 do i=1,p%nc
  call check(p%code(i)%op/=op_date_and_time,'user procedure takes priority')
 enddo
 call accepted('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(d,v)'//nl// &
  'character(8),optional,intent(out)::d'//nl//'integer,optional,intent(out)::v(:)'//nl// &
  'call date_and_time(date=d,values=v)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(d)'//nl// &
  'character(8),intent(in)::d'//nl//'call date_and_time(date=d)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
  'call date_and_time()'//nl//'end subroutine'//nl//'end program')
 print *,checks,' DATE_AND_TIME parser checks passed'
contains
 subroutine accepted(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code==0,'accepted source')
 end subroutine
 subroutine rejected(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code/=0,'rejected source')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,' check ',checks
  if(allocated(diag%message))print *,diag%message
  stop 1
 end subroutine
end program
