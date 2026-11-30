! SPDX-License-Identifier: MIT
program test_open_newunit_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,v,st,a(2)'//nl//'real::x'//nl
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(src('open(newunit=u,file="x",action="read",status="old")'))
 call accepted(src('open(file="x",action="read",newunit=u,iostat=st)'))
 call accepted(src('open(newunit=u,file="x",action="write",status="replace")'))
 call accepted(src('open(newunit=u,file="x",status="replace")'))
 call accepted(src('open(newunit=u,file="x",action="write",position="append")'))
 call accepted(src('open(newunit=u,file="x",action="read",err=10,iostat=st)'//nl//'10 stop'))
 call accepted('program p'//nl//'contains'//nl//'integer function f(filename)result(r)'//nl// &
  'character(*),intent(in)::filename'//nl//'integer::u'//nl// &
  'open(newunit=u,file=filename,action="read",status="old")'//nl//'r=1'//nl//'end function'//nl//'end program')
 call rejected(src('open(unit=u,newunit=v,file="x",action="read")'))
 call rejected(src('open(u,newunit=v,file="x",action="read")'))
 call rejected(src('open(newunit=u,unit=v,file="x",action="read")'))
 call rejected(src('open(newunit=u,newunit=v,file="x",action="read")'))
 call rejected(src('open(newunit=u,action="read")'))
 call rejected(src('open(file="x",action="read")'))
 call rejected(src('open(newunit=u+0,file="x",action="read")'))
 call rejected(src('open(newunit=(u),file="x",action="read")'))
 call rejected(src('open(newunit=1,file="x",action="read")'))
 call rejected(src('open(newunit=a(1),file="x",action="read")'))
 call rejected(src('open(newunit=x,file="x",action="read")'))
 call rejected(src('open(newunit=u,file="x",action="read",iostat=u)'))
 call rejected(src('close(newunit=u)'))
 call rejected(src('do u=1,2'//nl//'open(newunit=u,file="x",action="read")'//nl//'end do'))
 call rejected(src('do st=1,2'//nl//'open(newunit=u,file="x",action="read",iostat=st)'//nl//'end do'))
 call rejected('program p'//nl//'integer,parameter::u=1'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u)'//nl//'integer,intent(in)::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f()'//nl//'integer::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'simple subroutine f()'//nl//'integer::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'integer(8)::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(u)'//nl//'integer,intent(out)::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u)'//nl// &
  'integer,intent(out),optional::u'//nl//'open(newunit=u,file="x",action="read")'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'integer,pointer::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f()'//nl//'integer,save::u'//nl// &
  'open(newunit=u,file="x",action="read")'//nl//'end subroutine'//nl//'end program')
 print *,checks,' OPEN NEWUNIT parser checks passed'
contains
 function src(body)result(s)
  character(*),intent(in)::body
  character(:),allocatable::s
  s='program p'//nl//decl//body//nl//'end program'
 end function
 subroutine accepted(s)
  character(*),intent(in)::s
  call parse_subset(s,p,d)
  call check(d%code==0,'accepted')
 end subroutine
 subroutine rejected(s)
  character(*),intent(in)::s
  call parse_subset(s,p,d)
  call check(d%code/=0,'rejected')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,' check',checks
  if(allocated(d%message))print *,d%message
  stop 1
 end subroutine
end program
