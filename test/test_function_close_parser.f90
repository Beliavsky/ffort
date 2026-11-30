! SPDX-License-Identifier: MIT
program test_function_close_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(fn('close(u)'))
 call accepted(fn('close(unit=u,iostat=st)'))
 call accepted(fn('close(u,status="keep",iostat=st)'))
 call rejected(fn('close(u)','impure '))
 call accepted(fn('close(u)','impure elemental '))
 call rejected(fn('close(u)','pure '))
 call rejected(fn('close(u)','simple '))
 call rejected(fn('close(u)','elemental '))
 call rejected(fn('close(u,status="delete")'))
 call rejected(fn('close(u+0)'))
 call rejected(fn('close(u,iostat=u)'))
 call rejected(fn('close(u,err=10)'))
 call accepted(fn('open(u,file="x",action="read")'))
 call accepted(fn('open(u,file="x",action="write",status="replace")'))
 call accepted(fn('write(u,*)1'))
 call rejected(fn('backspace(u)'))
 call accepted(chain(''))
 call accepted(chain('impure elemental '))
 call rejected(chain('pure '))
 call rejected(chain('simple '))
 call rejected(bridge('impure elemental ','','close(u)'))
 call rejected(bridge('','impure elemental ','close(u)'))
 call accepted(bridge('','impure elemental ','r=u'))
 call accepted('program p'//nl//'contains'//nl//'recursive integer function f(u,n)result(r)'//nl// &
 'integer,intent(in)::u,n'//nl//'if(n>0)then'//nl//'r=f(u,n-1)'//nl//'else'//nl// &
 'close(u)'//nl//'r=0'//nl//'endif'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'integer::r(2)'//nl//'close(u)'//nl//'r=1'//nl//'end function'//nl//'end program')
 print *,checks,' function CLOSE parser checks passed'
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
 'subroutine closer(u)'//nl//'integer,intent(in)::u'//nl//'close(u)'//nl//'end subroutine'//nl// &
 'end module'//nl//'program p'//nl//'end program'
 end function
 function bridge(first,second,body)result(src)
 character(*),intent(in)::first,second,body
 character(:),allocatable::src
 src='program p'//nl//'contains'//nl//first//'integer function f(u)result(r)'//nl// &
 'integer,intent(in)::u'//nl//'r=g(u)'//nl//'close(u)'//nl//'end function'//nl// &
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
