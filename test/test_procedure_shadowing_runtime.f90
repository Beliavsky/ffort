! SPDX-License-Identifier: MIT
program test_procedure_shadowing_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 character(:),allocatable::source,body
 integer::checks=0,k
 do k=1,4
 select case(k)
 case(1)
 body='integer function g()'//nl//'integer::f'//nl//'f=3'//nl//'g=f'//nl//'end function'
 case(2)
 body='integer function g()'//nl//'integer::f(2)'//nl//'f=[2,3]'//nl//'g=f(2)'//nl//'end function'
 case(3)
 body='integer function g()'//nl//'g=h(3)'//nl//'end function'//nl// &
 'integer function h(f)'//nl//'integer,intent(in)::f'//nl//'h=f'//nl//'end function'
 case(4)
 body='function g() result(f)'//nl//'integer::f'//nl//'f=3'//nl//'end function'
 end select
 source='module m'//nl//'contains'//nl//'integer function f()'//nl//'f=9'//nl// &
 'end function'//nl//body//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'integer::x'//nl//'x=g()'//nl//'if(x/=3)error stop 1'//nl//'x=f()'//nl// &
 'if(x/=9)error stop 2'//nl//'end program'
 call compile(source)
 call execute_program(p,d);call check(d%code==0,'local shadow executes without redirecting sibling function')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'independent execution retains scoped identities')
 enddo
 do k=1,4
 select case(k)
 case(1)
 body='integer function g()'//nl//'integer::f'//nl//'f=3'//nl//'g=f'//nl//'end function'
 case(2)
 body='integer function g()'//nl//'integer::f(2)'//nl//'f=[2,3]'//nl//'g=f(2)'//nl//'end function'
 case(3)
 body='integer function g()'//nl//'g=h(3)'//nl//'end function'//nl// &
 'integer function h(f)'//nl//'integer,intent(in)::f'//nl//'h=f'//nl//'end function'
 case(4)
 body='function g() result(f)'//nl//'integer::f'//nl//'f=3'//nl//'end function'
 end select
 source='module m'//nl//'interface f'//nl//'module procedure specific'//nl// &
 'end interface'//nl//'contains'//nl//'integer function specific()'//nl//'specific=9'//nl// &
 'end function'//nl//body//nl//'integer function sibling()'//nl//'sibling=f()'//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'integer::x'//nl//'x=g()'//nl//'if(x/=3)error stop 1'//nl//'x=sibling()'//nl// &
 'if(x/=9)error stop 2'//nl//'x=f()'//nl//'if(x/=9)error stop 3'//nl//'end program'
 call compile(source)
 call execute_program(p,d);call check(d%code==0,'host generic shadow and sibling generic call')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'generic identities survive independent execution')
 enddo
 source='module m'//nl//'interface str'//nl//'module procedure specific'//nl// &
 'end interface'//nl//'contains'//nl//'function specific() result(r)'//nl// &
 'character(3)::r'//nl//"r='yes'"//nl//'end function'//nl// &
 'function join() result(str)'//nl//'character(3)::str'//nl//"str='abc'"//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'character(3)::x'//nl//'x=join()'//nl//"if(x/='abc')error stop 1"//nl// &
 'x=str()'//nl//"if(x/='yes')error stop 2"//nl//'end program'
 call compile(source)
 call execute_program(p,d);call check(d%code==0,'CHARACTER result hides generic like utility join')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'CHARACTER generic shadow reset')
 print *,'PASS: procedure shadowing runtime checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d)
 call check(d%code==0,'parse source')
 call verify_frontend(text,p,d)
 call check(d%code==0,'bind source')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,'FAIL ',checks,': ',label
 if(allocated(d%message))print *,d%message
 stop 1
 endif
 end subroutine
end program
