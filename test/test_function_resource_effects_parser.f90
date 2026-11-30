! SPDX-License-Identifier: MIT
program test_function_resource_effects_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(fn('inquire(file="x",number=st)'))
 call accepted(fn('inquire(file="x",number=st,iostat=s)'))
 call accepted(fn('inquire(unit=u,opened=opened)'))
 call accepted(fn('inquire(unit=u,opened=opened,iostat=s)'))
 call accepted(fn('write(u,*)1'))
 call accepted(fn('write(u,"(i0)")1'))
 call accepted(fn('write(u,"(i0)",iostat=s)1'))
 call accepted(fn('write(u,*)'))
 call rejected(fn('inquire(unit=u,opened=opened)','pure '))
 call rejected(fn('inquire(file="x",number=st)','simple '))
 call rejected(fn('write(u,*)1','pure '))
 call rejected(fn('write(u,*)1','simple '))
 call rejected(fn('inquire(file="x",number=u)'))
 call rejected(fn('inquire(file="x",number=st,iostat=st)'))
 call rejected(fn('inquire(unit=u,opened=opened,iostat=u)'))
 call rejected(fn('inquire(unit=u,name=name)'))
 call rejected(fn('backspace(u)'))
 call accepted(chain('','subroutine','inquire(unit=u,opened=opened)'))
 call accepted(chain('','subroutine','write(u,*)1'))
 call rejected(chain('pure ','subroutine','inquire(unit=u,opened=opened)'))
 call rejected(chain('simple ','subroutine','write(u,*)1'))
 call rejected(chain('impure elemental ','function','inquire(unit=u,opened=opened)'))
 call rejected(reverse_chain())
 call accepted(fn('r=g(u)'//nl//'write(u,*)1','', &
  'impure elemental integer function g(u)result(r)'//nl//'integer,intent(in)::u'//nl// &
  'r=u'//nl//'end function'))
 call rejected('module m'//nl//'integer::state'//nl//'contains'//nl//'integer function f()result(r)'//nl// &
  'state=1'//nl//'r=1'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'end program')
 call accepted(fn('inquire(unit=u,opened=opened)','impure elemental '))
 call accepted(fn('write(u,*)1','impure elemental '))
 call accepted(fn('if(u>1)r=f(u-1)'//nl//'inquire(unit=u,opened=opened)','recursive '))
 print *,checks,' function resource effects parser checks passed'
contains
 function fn(body,prefix,extra)result(src)
  character(*),intent(in)::body
  character(*),intent(in),optional::prefix,extra
  character(:),allocatable::src,pre
  pre='';if(present(prefix))pre=prefix
  src='module m'//nl//'contains'//nl//pre//'integer function f(u)result(r)'//nl// &
   'integer,intent(in)::u'//nl//'integer::st,s'//nl//'logical::opened'//nl//'character(20)::name'//nl// &
   body//nl//'r=1'//nl//'end function'//nl
  if(present(extra))src=src//extra//nl
  src=src//'end module'//nl//'program p'//nl//'end program'
 end function
 function chain(prefix,kind,body)result(src)
  character(*),intent(in)::prefix,kind,body
  character(:),allocatable::src,callline,header,tail
  if(kind=='subroutine')then
   callline='call g(u)';header='subroutine g(u)';tail='end subroutine'
  else
   callline='r=g(u)';header='integer function g(u)result(v)';tail='v=1'//nl//'end function'
  endif
  src='module m'//nl//'contains'//nl//prefix//'integer function f(u)result(r)'//nl// &
   'integer,intent(in)::u'//nl//callline//nl//'r=1'//nl//'end function'//nl// &
   header//nl//'integer,intent(in)::u'//nl//'logical::opened'//nl//body//nl//tail//nl// &
   'end module'//nl//'program p'//nl//'end program'
 end function
 function reverse_chain()result(src)
  character(:),allocatable::src
  src=fn('r=g(u)','', &
   'impure elemental integer function g(u)result(r)'//nl//'integer,intent(in)::u'//nl// &
   'logical::opened'//nl//'inquire(unit=u,opened=opened)'//nl//'r=1'//nl//'end function')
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
