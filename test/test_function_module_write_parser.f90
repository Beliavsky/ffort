! SPDX-License-Identifier: MIT
program test_function_module_write_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(module_case('integer::a(2,2)','function f(i) result(r)','a(i,1)=r'))
 call accepted(module_case('integer(8)::a(2,2)','recursive function f(i) result(r)', &
  'if(i>1) r=f(i-1)'//nl//'a(i,1)=r'))
 call accepted(module_case('integer::a(2,2)','function f(i) result(r)', &
  'a(i,1)=r', 'integer function g()'//nl//'g=f(1)'//nl//'end function'))
 call accepted(module_case('integer::a(2)','function f(i) result(r)','a(i)=r'))
 call accepted(module_case('real(8)::a(2,2,2)','function f(i) result(r)','a(i,1,1)=r'))
 call rejected(module_case('integer,allocatable::a(:,:)','function f(i) result(r)','a(i,1)=r'))
 call rejected(module_case('integer,pointer::a(:,:)','function f(i) result(r)','a(i,1)=r'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','a(i,1)=g()', &
  'integer function g()'//nl//'g=1'//nl//'end function'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','a(g(),1)=r', &
  'integer function g()'//nl//'g=1'//nl//'end function'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','call put()', &
  'subroutine put()'//nl//'a(1,1)=1'//nl//'end subroutine'))
 call rejected(module_case('integer::a(2,2)','pure function f(i) result(r)','a(i,1)=r'))
 call rejected(module_case('integer::a(2,2)','simple function f(i) result(r)','a(i,1)=r'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)', &
  'a(i,1)=r','pure integer function g()'//nl//'g=f(1)'//nl//'end function'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)', &
  'a(i,1)=r','simple integer function g()'//nl//'g=f(1)'//nl//'end function'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','a=r'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','a(i,:)=r'))
 call rejected(module_case('integer::a','function f(i) result(r)','a=r'))
 call rejected(module_case('integer,allocatable::a(:,:)','function f(i) result(r)','allocate(a(2,2))'))
 call rejected(module_case('integer,parameter::a(2,2)=1','function f(i) result(r)','a(i,1)=r'))
 call rejected('program p'//nl//'contains'//nl//'function f() result(r)'//nl// &
  'integer::r'//nl//'integer,save::a(2,2)'//nl//'a(1,1)=1'//nl//'r=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'integer::a(2,2)'//nl//'contains'//nl//'function f() result(r)'//nl// &
  'integer::r'//nl//'a(1,1)=1'//nl//'r=1'//nl//'end function'//nl//'end program')
 call rejected('module m'//nl//'integer::a(2,2)'//nl//'end module'//nl// &
  'module n'//nl//'use m,only:cache=>a'//nl//'contains'//nl//'integer function f()'//nl// &
  'cache(1,1)=7'//nl//'f=7'//nl//'end function'//nl//'end module'//nl// &
  'program p'//nl//'use n'//nl//'integer::x'//nl//'x=f()'//nl//'end program')
 call rejected('module m'//nl//'integer::a(2,2)'//nl//'contains'//nl//'integer function f(i)'//nl// &
  'integer,intent(in)::i'//nl//'i=2'//nl//'a(i,1)=1'//nl//'f=1'//nl//'end function'//nl// &
  'end module'//nl//'program p'//nl//'use m'//nl//'end program')
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)','read(*,*)a(i,1)'))
 call rejected(module_case('real::a(2,2)','function f(i) result(r)','call random_number(a)'))
 call rejected(module_case('integer::a(2,2)','function f(i) result(r)', &
  'a(i,1)=r','impure elemental integer function g()'//nl//'g=f(1)'//nl//'end function'))
 call accepted('module m'//nl//'integer::a(2,2)'//nl//'end module'//nl// &
  'module n'//nl//'use m,only:a'//nl//'contains'//nl//'integer function f()'//nl// &
  'a(1,1)=7'//nl//'f=7'//nl//'end function'//nl//'end module'//nl// &
  'program p'//nl//'use n'//nl//'integer::x'//nl//'x=f()'//nl//'end program')
 print *,checks,' function module-write parser checks passed'
contains
 function module_case(decl,header,body,extra) result(src)
  character(*),intent(in)::decl,header,body
  character(*),intent(in),optional::extra
  character(:),allocatable::src
  src='module m'//nl//decl//nl//'contains'//nl//header//nl// &
   'integer,intent(in)::i'//nl//'integer::r'//nl//'r=i'//nl//body//nl//'end function'//nl
  if(present(extra))src=src//extra//nl
  src=src//'end module'//nl//'program p'//nl//'use m'//nl//'integer::x'//nl//'x=f(1)'//nl//'end program'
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
