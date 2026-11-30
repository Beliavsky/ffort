! SPDX-License-Identifier: MIT
program test_procedure_shadowing_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::host='integer function ivec(n)result(r)'//nl//'integer,intent(in)::n'//nl// &
  'r=n+1'//nl//'end function'//nl
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0,j,elements,calls
 call accepted(wrap('integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec(:)'//nl// &
  'r=ivec(1)'//nl//'end function'))
 elements=0;calls=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_element)elements=elements+1
  if(p%expressions(j)%kind==ex_user_call)calls=calls+1
 enddo
 call check(elements==1.and.calls==0,'shadowed array binds data not procedure')
 call accepted(wrap('integer function f()result(r)'//nl//'integer::ivec(2)'//nl// &
  'ivec=1'//nl//'r=ivec(1)'//nl//'end function'))
 call accepted(wrap('integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec'//nl// &
  'r=ivec'//nl//'end function'))
 call accepted(wrap('integer function f()result(r)'//nl//'integer::ivec'//nl// &
  'ivec=1'//nl//'r=ivec'//nl//'end function'))
 call accepted(wrap('integer function f()result(r)'//nl//'r=ivec(2)'//nl//'end function'))
 calls=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_user_call)calls=calls+1
 enddo
 call check(calls==1,'unshadowed function call preserved')
 call rejected(wrap('integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec'//nl// &
  'r=ivec(1)'//nl//'end function'))
 call rejected(wrap('integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec(:)'//nl// &
  'call ivec(1)'//nl//'r=1'//nl//'end function'))
 call rejected(wrap('integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec'//nl// &
  'call ivec(1)'//nl//'r=1'//nl//'end function'))
 call rejected('module m'//nl//'contains'//nl//host//'end module'//nl//'program p'//nl// &
  'use m'//nl//'integer::ivec'//nl//'end program')
 call rejected('module m'//nl//'contains'//nl//host//'end module'//nl//'program p'//nl// &
  'use m,only:ivec'//nl//'integer::ivec'//nl//'end program')
 call accepted('module m'//nl//'contains'//nl//host//'end module'//nl//'module n'//nl// &
  'use m,only:ivec'//nl//'contains'//nl//'integer function f(ivec)result(r)'//nl// &
  'integer,intent(in)::ivec'//nl//'r=ivec'//nl//'end function'//nl//'end module'//nl// &
  'program p'//nl//'end program')
 call rejected(wrap('integer function f()result(r)'//nl//'integer::f'//nl//'r=1'//nl//'end function'))
 call rejected('program p'//nl//'contains'//nl//'subroutine outer()'//nl//'integer::child'//nl// &
  'contains'//nl//'subroutine child()'//nl//'end subroutine'//nl//'end subroutine'//nl//'end program')
 call rejected(wrap('subroutine f(random_number)'//nl//'integer,intent(in)::random_number'//nl// &
  'real::x'//nl//'call random_number(x)'//nl//'end subroutine'))
 call rejected(wrap('subroutine f(random_seed)'//nl//'integer,intent(in)::random_seed'//nl// &
  'call random_seed()'//nl//'end subroutine'))
 call accepted(wrap('pure integer function f(ivec)result(r)'//nl//'integer,intent(in)::ivec(:)'//nl// &
  'r=ivec(1)'//nl//'end function'))
 call rejected(wrap('integer function f()result(r)'//nl//'integer::ivec'//nl// &
  'r=ivec(1)'//nl//'end function'))
 call rejected('program p'//nl//'call')
 call rejected('program p'//nl//'call'//nl//'end program')
 call rejected('program p'//nl//'call'//nl)
 call rejected('program p'//nl//'integer::x'//nl//'call x')
 call accepted(generic_wrap('function join()result(str)'//nl//'character(4)::str'//nl// &
  'str="join"'//nl//'end function'))
 call accepted(generic_wrap('integer function f(str)result(r)'//nl//'integer,intent(in)::str'//nl// &
  'r=str'//nl//'end function'))
 call accepted(generic_wrap('integer function f()result(r)'//nl//'integer::str(2)'//nl// &
  'str=3'//nl//'r=str(1)'//nl//'end function'))
 call accepted(generic_wrap('integer function f()result(r)'//nl//'r=str(1)'//nl//'end function'))
 call rejected(generic_wrap('subroutine f(str)'//nl//'integer,intent(in)::str'//nl// &
  'call str(1)'//nl//'end subroutine'))
 call rejected('module m'//nl//'interface str'//nl//'module procedure cvt'//nl//'end interface'//nl// &
  'contains'//nl//'integer function cvt(n)result(r)'//nl//'integer,intent(in)::n'//nl// &
  'r=n'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'use m,only:str'//nl// &
  'integer::str'//nl//'end program')
 print *,checks,' procedure shadowing parser checks passed'
contains
 function generic_wrap(body)result(s)
  character(*),intent(in)::body
  character(:),allocatable::s
  s='module m'//nl//'interface str'//nl//'module procedure cvt'//nl//'end interface'//nl// &
   'contains'//nl//'integer function cvt(n)result(r)'//nl//'integer,intent(in)::n'//nl// &
   'r=n+1'//nl//'end function'//nl//body//nl//'end module'//nl//'program p'//nl//'end program'
 end function
 function wrap(body)result(s)
  character(*),intent(in)::body
  character(:),allocatable::s
  s='module m'//nl//'contains'//nl//host//body//nl//'end module'//nl//'program p'//nl//'end program'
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
