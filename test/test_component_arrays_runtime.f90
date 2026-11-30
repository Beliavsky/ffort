! SPDX-License-Identifier: MIT
program test_component_arrays_runtime
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime,only:execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(:),allocatable::src,body
integer::n,checks
type(program_t)::p
type(diagnostic_t)::d
logical::good
checks=0
 do n=1,9
 good=.true.
 body='if(allocated(a%v)) error stop 1'//nl//'allocate(a%v(2,3))'//nl// &
 'if(size(a%v)/=6) error stop 2'//nl//'a%v=2.0_8'//nl//'a%v(2,3)=7.0_8'//nl// &
 'b=a'//nl//'a%v(2,3)=9.0_8'//nl//'if(b%v(2,3)/=7.0_8) error stop 3'//nl// &
 'deallocate(a%v)'//nl//'if(.not.allocated(b%v)) error stop 4'//nl// &
 'allocate(a%names(2))'//nl//"a%names='abcdef'"//nl//"if(a%names(1)/='abcd') error stop 5"//nl
 select case(n)
 case(2)
 body='allocate(a%v(0,3))'//nl//'if(size(a%v)/=0) error stop 1'//nl//'b=a'//nl// &
 'if(.not.allocated(b%v)) error stop 2'//nl//'deallocate(a%v)'//nl//'if(size(b%v)/=0) error stop 3'//nl
 case(3)
 body='allocate(a%v(2,3))'//nl//'a%v(1,1)=2.0_8'//nl//'print *,a%v(1,2)'//nl;good=.false.
 case(4)
 body='print *,size(a%v)'//nl;good=.false.
 case(5)
 body='allocate(a%v(2,3))'//nl//'a%v=2.0_8'//nl//'print *,a%v(3,1)'//nl;good=.false.
 case(6)
 body='allocate(a%v(1000,1000))'//nl;good=.false.
 case(7)
 body='allocate(a%v(1,1))'//nl//'allocate(a%v(1,1))'//nl;good=.false.
 case(8)
 body='allocate(a%v(2,3))'//nl//'a%v(1,1)=2.0_8'//nl//'b=a'//nl//'print *,b%v(2,2)'//nl;good=.false.
 case(9)
 body='allocate(a%v(-2:1,0:2))'//nl//'if(any(lbound(a%v)/=[-2,0])) error stop 1'//nl// &
 'if(any(ubound(a%v)/=[1,2])) error stop 2'//nl//'if(lbound(a%v,2)/=0) error stop 3'//nl// &
 'deallocate(a%v)'//nl//'allocate(a%v(0,3))'//nl//'if(any(lbound(a%v)/=[1,1])) error stop 4'//nl// &
 'if(any(ubound(a%v)/=[0,3])) error stop 5'//nl
 end select
 src='module m'//nl//'type::box'//nl//'real(kind=8),allocatable::v(:,:)'//nl// &
 'character(4),allocatable::names(:)'//nl//'integer::tag=0'//nl//'end type'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'type(box)::a,b'//nl//body//'end program'//nl
 d=diagnostic_t();call parse_subset(src,p,d)
 if(d%code/=0)then
 print *,n,d%message;error stop 'component array parse failed'
 end if
 call execute_program(p,d)
 if((d%code==0).neqv.good)then
 print *,n,d%code
 if(allocated(d%message))print *,d%message
 error stop 'component array runtime expectation'
 end if
 checks=checks+1
 end do
 print *,'PASS: component array runtime checks:',checks
end program
