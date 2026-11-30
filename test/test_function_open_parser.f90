! SPDX-License-Identifier: MIT
program test_function_open_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(fn('open(u,file="x",action="read",status="old")'))
 call accepted(fn('open(unit=u,file="x",action="read",status="old",iostat=st)'))
 call accepted(fn('open(u,file="x",action="write",status="replace")'))
 call accepted(fn('open(u,file="x",status="replace")'))
 call accepted(fn('open(u,file="x",action="write",status="old",position="append")'))
 call accepted(fn('open(u,file="x",action="read",status="old")','impure elemental '))
 call rejected(fn('open(u,file="x",action="read",status="old")','pure '))
 call rejected(fn('open(u,file="x",action="read",status="old")','simple '))
 call rejected(fn('open(u,file="x",action="read",status="old")','elemental '))
 call rejected(fn('open(u,file="x",action="read",status="old")','impure '))
 call rejected(fn('open(newunit=u,file="x",action="read",status="old")'))
 call rejected(fn('open(u+0,file="x",action="read",status="old")'))
 call rejected(fn('open(u,file="x",action="readwrite")'))
 call accepted(fn('write(u,*)1'))
 call rejected(fn('backspace(u)'))
 call rejected(fn('inquire(unit=u,number=st)'))
 call accepted(fn('open(u,file="x",action="read")'))
 call accepted(fn('close(u)'))
 call accepted(chain(''))
 call accepted(chain('impure elemental '))
 call rejected(chain('pure '))
 call rejected(chain('simple '))
 call rejected(bridge('impure elemental ','','open(u,file="x",action="read",status="old")'))
 call rejected(bridge('','impure elemental ','open(u,file="x",action="read",status="old")'))
 call accepted(bridge('','impure elemental ','r=u'))
 call accepted('program p'//nl//'contains'//nl//'recursive integer function f(u,n)result(r)'//nl// &
 'integer,intent(in)::u,n'//nl//'if(n>0)then'//nl//'r=f(u,n-1)'//nl//'else'//nl// &
 'open(u,file="x",action="read",status="old")'//nl//'r=0'//nl//'endif'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'integer::r(2)'//nl//'open(u,file="x",action="read",status="old")'//nl//'r=1'//nl//'end function'//nl//'end program')
 call accepted(fn('open(u,file="x",action="read",status="unknown")'))
 call rejected(fn('open(u,file="x",status="old")'))
 call rejected(fn('open(u,file="x",action="read",status="replace")'))
 print *,checks,' function OPEN parser checks passed'
contains
 function fn(body,prefix)result(src)
 character(*),intent(in)::body
 character(*),intent(in),optional::prefix
 character(:),allocatable::src,pre
 pre='';if(present(prefix))pre=prefix
 src='program p'//nl//'contains'//nl//pre//'integer function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'integer::st'//nl//body//nl//'r=1'//nl//'end function'//nl//'end program'
 end function
 function chain(prefix)result(src)
 character(*),intent(in)::prefix
 character(:),allocatable::src
 src='module m'//nl//'contains'//nl//prefix//'integer function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'call closer(u)'//nl//'r=1'//nl//'end function'//nl// &
 'subroutine closer(u)'//nl//'integer,intent(in)::u'//nl//'open(u,file="x",action="read",status="old")'//nl//'end subroutine'//nl// &
 'end module'//nl//'program p'//nl//'end program'
 end function
 function bridge(first,second,body)result(src)
 character(*),intent(in)::first,second,body
 character(:),allocatable::src
 src='program p'//nl//'contains'//nl//first//'integer function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'r=g(u)'//nl//'open(u,file="x",action="read",status="old")'//nl//'end function'//nl// &
 second//'integer function g(u)result(r)'//nl//'integer,intent(in)::u'//nl//body//nl// &
 'r=1'//nl//'end function'//nl//'end program'
 end function
 subroutine accepted(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code==0,'accepted')
 end subroutine
 subroutine rejected(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code/=0,'rejected')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
