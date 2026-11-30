! SPDX-License-Identifier: MIT
program test_read_end_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,n,i'//nl//'character(8)::text'//nl
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0,k
 call accepted(src('read(u,*,end=10)'//nl//'10 continue'))
 k=p%entry_pc
 call check(p%code(k)%op==op_read_external.and.size(p%code(k)%items)==0,'empty list READ')
 call check(p%code(k)%end_expr>0.and.p%code(k)%end_target==k+1,'resolved END metadata')
 call accepted(src('do'//nl//'read(unit=u,fmt=*,end=10)'//nl//'n=n+1'//nl//'end do'//nl//'10 continue'))
 call accepted(src('read(u,*,end=10,iostat=st)n'//nl//'10 continue'))
 call accepted(src('read(u,*,iostat=st,end=10)n'//nl//'10 continue'))
 call accepted(src('read(u,*,end=0010)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=10)'//nl//'10 print *,1'))
 call rejected(src('read(u,*,end=10)'//nl//'10 stop'))
 call rejected(src('read(u,*,end=10)'))
 call rejected(src('10 continue'//nl//'read(u,*,end=10)'))
 call rejected(src('read(u,*,end=10)'//nl//'10 continue'//nl//'10 continue'))
 call rejected(src('10 continue'))
 call rejected(src('read(u,*,end=10,end=20)'//nl//'10 continue'//nl//'20 continue'))
 call rejected(src('read(u,*,iostat=st,iostat=n)'))
 call rejected(src('read(u,*,end=n)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=+10)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=10+0)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=10_4)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=0)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=100000)'//nl//'10 continue'))
 call rejected(src('read(u,*,end=10)'//nl//'10continue'))
 call rejected(src('read(text,*,end=10)n'//nl//'10 continue'))
 call rejected(src('read(u,"(a)",end=10)text'//nl//'10 continue'))
 call rejected(src('read(*,"(a)",end=10)text'//nl//'10 continue'))
 call rejected(src('do i=1,2'//nl//'read(u,*,end=10)'//nl//'end do'//nl//'10 continue'))
 call rejected(src('do'//nl//'read(u,*,end=10)'//nl//'10 continue'//nl//'end do'))
 call rejected(src('if(n>0)then'//nl//'read(u,*,end=10)'//nl//'end if'//nl//'10 continue'))
 call rejected(src('read(u,*,end=10)'//nl//'open(u,file="x",status="replace",err=20)'//nl// &
  '10 continue'//nl//'20 stop'))
 call rejected(src('open(u,file="x",status="replace",err=10)'//nl//'10 continue'))
 call accepted('program p'//nl//'contains'//nl//'integer function f(u)result(n)'//nl// &
  'integer,intent(in)::u'//nl//'n=0'//nl//'do'//nl//'read(u,*,end=1)'//nl// &
  'n=n+1'//nl//'end do'//nl//'1 continue'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure integer function f(u)result(n)'//nl// &
  'integer,intent(in)::u'//nl//'read(u,*,end=1)'//nl//'1 continue'//nl//'n=0'//nl// &
  'end function'//nl//'end program')
 print *,checks,' READ END parser checks passed'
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
