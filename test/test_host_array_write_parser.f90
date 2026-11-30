! SPDX-License-Identifier: MIT
program test_host_array_write_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 character(*),parameter::nl=new_line('a')
 integer::checks=0
 call accepted(fixture('integer,intent(inout)::a(:)','a(1)=a(1)+1'))
 call accepted(fixture('integer,intent(out)::a(:)','a(1)=7'))
 call accepted(fixture('integer,intent(inout)::a(2)','a(2)=7'))
 call accepted(fixture('integer,intent(inout)::a(:)','a(1)=a(2)','recursive '))
 call accepted(fixture('integer,intent(inout)::a(:)','if(k>0)call child(k-1)'//nl//'a(1)=a(1)+1','recursive '))
 call rejected(fixture('integer,intent(in)::a(:)','a(1)=7'))
 call rejected(fixture('integer,optional,intent(inout)::a(:)','a(1)=7'))
 call rejected(fixture('integer,allocatable,intent(inout)::a(:)','a(1)=7'))
 call rejected(fixture('integer,pointer,intent(inout)::a(:)','a(1)=7'))
 call rejected(fixture('integer,intent(inout)::a(:)','a=7'))
 call rejected(fixture('integer,intent(inout)::a(:)','a(:)=7'))
 call rejected(fixture('integer,intent(inout)::a(:)','a(1)=7','pure '))
 call rejected(fixture('integer,intent(inout)::a(:)','a(1)=7','simple '))
 call rejected(fixture('integer,intent(inout)::a(:)','a(1)=7','', 'pure '))
 call rejected(fixture('integer,intent(inout)::a(:)','a(1)=7','', 'simple '))
 call rejected(fixture('integer,intent(inout)::a(:)','a(1)=g()'))
 call rejected(fixture('integer,intent(inout)::a(:)','a(g())=7'))
 call rejected(sibling(.false.))
 call rejected(sibling(.true.))
 call rejected(scalar_capture())
 print *,checks,' host array write parser checks passed'
contains
 function fixture(decl,body,child_prefix,root_prefix)result(src)
  character(*),intent(in)::decl,body
  character(*),intent(in),optional::child_prefix,root_prefix
  character(:),allocatable::src,cp,rp
  cp='';rp=''
  if(present(child_prefix))cp=child_prefix
  if(present(root_prefix))rp=root_prefix
  src='module m'//nl//'contains'//nl//rp//'integer function f()result(r)'//nl// &
   'integer::a(2)'//nl//'a=1'//nl//'call host(a)'//nl//'r=sum(a)'//nl//'end function'//nl// &
   'subroutine host(a)'//nl//decl//nl//'call child(2)'//nl//'contains'//nl// &
   cp//'subroutine child(k)'//nl//'integer,intent(in)::k'//nl//body//nl//'end subroutine'//nl// &
   'end subroutine'//nl//'integer function g()result(r)'//nl//'r=1'//nl//'end function'//nl// &
   'end module'//nl//'program p'//nl//'end program'
 end function
 function sibling(reenter)result(src)
  logical,intent(in)::reenter
  character(:),allocatable::src,extra
  extra=''
  if(reenter)extra='if(a(1)<0)call host(a)'//nl
  src='module m'//nl//'contains'//nl//'recursive subroutine host(a)'//nl// &
   'integer,intent(inout)::a(:)'//nl//'integer::r'//nl//'r=peek()'//nl//'contains'//nl// &
   'integer function peek()result(r)'//nl//extra//'call child()'//nl//'r=a(1)'//nl// &
   'end function'//nl//'subroutine child()'//nl//'a(1)=7'//nl//'end subroutine'//nl// &
   'end subroutine'//nl//'end module'//nl//'program p'//nl//'end program'
 end function
 function scalar_capture()result(src)
  character(:),allocatable::src
  src='module m'//nl//'contains'//nl//'integer function f()result(r)'//nl// &
   'call host(r)'//nl//'end function'//nl//'subroutine host(a)'//nl// &
   'integer,intent(out)::a'//nl//'call child()'//nl//'contains'//nl// &
   'subroutine child()'//nl//'a=1'//nl//'end subroutine'//nl//'end subroutine'//nl// &
   'end module'//nl//'program p'//nl//'end program'
 end function
 subroutine accepted(src)
  character(*),intent(in)::src
  call parse_subset(src,p,d)
  call check(d%code==0,'accept')
 end subroutine
 subroutine rejected(src)
  character(*),intent(in)::src
  call parse_subset(src,p,d)
  call check(d%code/=0,'reject')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,checks
  if(allocated(d%message))print *,d%message
  stop 1
 end subroutine
end program
