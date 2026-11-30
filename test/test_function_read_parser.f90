! SPDX-License-Identifier: MIT
program test_function_read_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(fn('integer::v','read(u,*,iostat=st)v'))
 call accepted(fn('character(8)::v','read(u,"(A)",iostat=st)v'))
 call accepted(fn('character(8)::v'//nl//'character(3)::fmt','read(u,fmt,iostat=st)v'))
 call accepted(fn('character(8)::v(2)','read(u,*,iostat=st)v(1)'))
 call accepted(fn('integer::v(2,3)','read(u,*,iostat=st)v(1,:)'))
 call accepted(fn('integer::v(2,2,3)'//nl//'character::c(1)','read(u,*,iostat=st)c,v(1,1,:)'))
 call accepted(fn('integer::v','read(u,*)'))
 call accepted(fn('character(8)::line'//nl//'integer::v','read(line,*,iostat=st)v'))
 call accepted(fn('character(8)::line'//nl//'integer::v','read(line,*,iostat=st)v','pure '))
 call rejected(fn('integer::v','read(u,*)v','pure '))
 call rejected(fn('integer::v','read(u,*)v','simple '))
 call accepted(fn('integer::v','read(u,*)v','impure elemental '))
 call rejected(fn('integer::v','read(u+0,*)v'))
 call rejected(fn('integer::v','read(u,"(i0)")v'))
 call rejected(fn('integer::v','read(u,*)v,v'))
 call rejected(fn('integer::v','read(u,*)u'))
 call accepted(fn('integer::v','open(unit=u,file="x",action="read")'))
 call accepted(fn('integer::v','close(u)'))
 call accepted(fn('integer::v','write(u,*)v'))
 call accepted(chain(''))
 call rejected(chain('pure '))
 call rejected(chain('simple '))
 call accepted(chain('impure elemental '))
 call accepted('program p'//nl//'contains'//nl//'integer function count_matches(u,string) result(n)'//nl// &
  'integer,intent(in)::u'//nl//'character(*),intent(in)::string'//nl// &
  'integer::st'//nl//'character(len(string))::cc'//nl//'n=0'//nl//'do'//nl// &
  'read(u,*,iostat=st)cc'//nl//'if(st/=0)exit'//nl//'if(cc==string)n=n+1'//nl// &
  'end do'//nl//'end function'//nl//'end program')
 call rejected('module m'//nl//'contains'//nl//'impure elemental integer function f(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'r=g(u)'//nl//'end function'//nl//'integer function g(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'call reader(u)'//nl//'r=1'//nl//'end function'//nl// &
  'subroutine reader(u)'//nl//'integer,intent(in)::u'//nl//'integer::v'//nl//'read(u,*)v'//nl// &
  'end subroutine'//nl//'end module'//nl//'program p'//nl//'end program')
 call rejected('module m'//nl//'contains'//nl//'integer function f(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'r=g(u)'//nl//'end function'//nl// &
  'impure elemental integer function g(u)result(r)'//nl//'integer,intent(in)::u'//nl// &
  'integer::v'//nl//'read(u,*)v'//nl//'r=1'//nl//'end function'//nl// &
  'end module'//nl//'program p'//nl//'end program')
 call accepted('module m'//nl//'contains'//nl//'integer function f(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'integer::v'//nl//'r=g(u)'//nl//'read(u,*)v'//nl// &
  'end function'//nl//'impure elemental integer function g(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'r=u'//nl//'end function'//nl// &
  'end module'//nl//'program p'//nl//'end program')
 print *,checks,' function READ parser checks passed'
contains
 function fn(decl,body,prefix)result(src)
  character(*),intent(in)::decl,body
  character(*),intent(in),optional::prefix
  character(:),allocatable::src,pre
  pre='';if(present(prefix))pre=prefix
  src='program p'//nl//'contains'//nl//pre//'integer function f(u) result(r)'//nl// &
   'integer,intent(in)::u'//nl//'integer::st'//nl//decl//nl//body//nl// &
   'r=1'//nl//'end function'//nl//'end program'
 end function
 function chain(prefix)result(src)
  character(*),intent(in)::prefix
  character(:),allocatable::src
  src='module m'//nl//'contains'//nl//prefix//'integer function f(u) result(r)'//nl// &
   'integer,intent(in)::u'//nl//'call reader(u)'//nl//'r=1'//nl//'end function'//nl// &
   'subroutine reader(u)'//nl//'integer,intent(in)::u'//nl//'integer::v'//nl// &
   'read(u,*)v'//nl//'end subroutine'//nl//'end module'//nl//'program p'//nl//'end program'
 end function
 subroutine accepted(src)
  character(*),intent(in)::src
  call parse_subset(src,p,d)
  call check(d%code==0,'accepted')
 end subroutine
 subroutine rejected(src)
  character(*),intent(in)::src
  call parse_subset(src,p,d)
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
