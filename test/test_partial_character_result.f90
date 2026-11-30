! SPDX-License-Identifier: MIT
program test_partial_character_result
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime,only:execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(:),allocatable::src,body,main,extra
integer::which,checks
logical::good
type(program_t)::p
type(diagnostic_t)::d
checks=0
 do which=1,10
 extra='';main="if(f('abc')/='cba') error stop 1"//nl
 body='integer::i'//nl//'do i=1,len(s)'//nl//'t(i:i)=s(len(s)-i+1:len(s)-i+1)'//nl//'end do'//nl
 good=.true.
 select case(which)
 case(2)
 main="if(f('')/='') error stop 1"//nl
 case(3)
 body="t(1:1)='x'"//nl//"t(1:1)='c'"//nl//"t(3:3)='a'"//nl//"t(2:2)='b'"//nl
 case(4)
 body="t(1:1)='c'"//nl//"t(3:3)='a'"//nl;good=.false.
 case(5)
 body="t(1:1)='c'"//nl//'print *,t'//nl//"t(2:3)='ba'"//nl;good=.false.
 case(6)
 body="t(1:1)='c'"//nl//"call clear(t)"//nl//"t(2:3)='ba'"//nl;good=.false.
 extra='subroutine clear(x)'//nl//'character(*),intent(out)::x'//nl//'end subroutine'//nl
 case(7)
 body="t(1:1)='z'"//nl//"t='xyz'"//nl//"t(1:1)='c'"//nl//"t(2:3)='ba'"//nl
 case(8)
 main="if(f('abc')/='cba') error stop 1"//nl//"if(f('xy')/='yx') error stop 2"//nl
 case(9)
 body="if(s=='abc') then"//nl//"t(1:1)='c'"//nl//"t(2:3)='ba'"//nl//"else"//nl//"t(2:3)='ba'"//nl//'end if'//nl
 main="if(f('abc')/='cba') error stop 1"//nl//"print *,f('xyz')"//nl;good=.false.
 case(10)
 body="t(1:1)='c'"//nl//"t(2:3)=t(1:2)"//nl;good=.false.
 end select
 src='module m'//nl//'contains'//nl//'function f(s) result(t)'//nl//'character(*),intent(in)::s'//nl// &
 'character(len(s))::t'//nl//body//'end function'//nl//extra//'end module'//nl// &
 'program p'//nl//'use m'//nl//main//'end program'//nl
 d=diagnostic_t();call parse_subset(src,p,d)
 if(d%code/=0)then
 print *,which,d%message;error stop 'partial result parse failed'
 end if
 call execute_program(p,d)
 if((d%code==0).neqv.good)then
 print *,which,good,d%code
 if(allocated(d%message))print *,d%message
 error stop 'partial result expectation failed'
 end if
 if(.not.good)then
 if(index(d%message,'uninitialized')==0)then
 print *,which,d%message;error stop 'wrong rejection reason'
 end if
 end if
 checks=checks+1
 end do
 print *,'PASS: partial CHARACTER result checks:',checks
end program
