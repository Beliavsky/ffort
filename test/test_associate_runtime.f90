! SPDX-License-Identifier: MIT
program test_associate_runtime
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime,only:execute_program
implicit none
character(*),parameter::nl=new_line('a')
type(program_t)::p,q
type(diagnostic_t)::d
character(:),allocatable::src,decl,body
integer::n,j,a,b,pc,checks
logical::good
checks=0
 do n=1,10
 decl='integer::v(-1:1),i'//nl
 body='v=[1,2,3]'//nl//'associate(a=>v)'//nl//'a=a*10'//nl//'end associate'//nl// &
 'if(any(v/=[10,20,30])) error stop 1'//nl
 good=.true.
 select case(n)
 case(2)
 body='associate(a=>v)'//nl//'if(lbound(a,1)/=-1) error stop 1'//nl//'a=4'//nl//'end associate'//nl// &
 'if(any(v/=4)) error stop 2'//nl
 case(3)
 decl='real::m(-2:3,0:9)'//nl
 body='associate(a=>m,b=>m(:,:))'//nl//'if(any(lbound(a)/=[-2,0])) error stop 1'//nl// &
 'if(any(lbound(b)/=[1,1])) error stop 2'//nl//'a=2.0'//nl//'b=b*3.0'//nl//'end associate'//nl// &
 'if(any(m/=6.0)) error stop 3'//nl
 case(4)
 body='i=2'//nl//'associate(a=>(i))'//nl//'i=9'//nl//'if(a/=2) error stop 1'//nl//'end associate'//nl
 case(5)
 body='associate(a=>2.0,b=>-12.0)'//nl//'associate(c=>a*a-b)'//nl// &
 'if(c/=16.0) error stop 1'//nl//'end associate'//nl//'end associate'//nl
 case(6)
 body='associate(a=>v)'//nl//'a(-1)=2'//nl//'print *,a'//nl//'end associate'//nl;good=.false.
 case(7)
 body='associate(a=>(i))'//nl//'print *,a'//nl//'end associate'//nl;good=.false.
 case(8)
 body='do i=1,3'//nl//'associate(a=>i+1)'//nl//'if(a/=i+1) error stop 1'//nl// &
 'end associate'//nl//'end do'//nl
 case(9)
 decl='logical::v(-1:1)'//nl
 body='associate(a=>v(:))'//nl//'a=.true.'//nl//'end associate'//nl//'if(.not.all(v)) error stop 1'//nl
 case(10)
 decl='integer::v(0)'//nl
 body='associate(a=>v,b=>v(:))'//nl//'a=1'//nl//'b=2'//nl// &
 'if(size(a)/=0.or.size(b)/=0) error stop 1'//nl//'end associate'//nl
 end select
 src='program p'//nl//decl//body//'end program'//nl
 call parse(src)
 call execute_program(p,d)
 call require((d%code==0).eqv.good,'execution')
 if(.not.good)call require(index(d%message,'uninitialized')>0,'undefined read diagnostic')
 end do
 src='program p'//nl//'integer::v(2)'//nl//'associate(a=>v)'//nl//'a=2'//nl//'end associate'//nl//'end program'//nl
 call parse(src)
 a=p%blocks(1)%associate_symbols(1);b=p%blocks(1)%associate_selectors(1)
 do n=1,7
 q=p
 select case(n)
 case(1);q%symbols(a)%rank=0
 case(2);q%symbols(a)%typ=ty_real
 case(3);q%symbols(1)%is_allocatable=.true.
 case(4);q%symbols(1)%is_pointer=.true.
 case(5);q%blocks(1)%associate_selectors(1)=q%ne+1
 case(6);q%expressions(b)%symbol=a
 case(7);q%symbols(a)%lexical_block=0
 end select
 d=diagnostic_t();call execute_program(q,d);call require(d%code/=0,'corrupt binding rejection')
 end do
 ! Forge a write into a readonly scalar snapshot, bypassing parser checks.
 src='program p'//nl//'integer::x'//nl//'associate(a=>2)'//nl//'x=3'//nl//'end associate'//nl//'end program'//nl
 call parse(src)
 a=p%blocks(1)%associate_symbols(1)
 do j=1,p%nc
 if(p%code(j)%op==op_assign)p%code(j)%symbol=a
 end do
 d=diagnostic_t();call execute_program(p,d)
 call require(d%code/=0,'readonly snapshot forged write')
 print *,'PASS: ASSOCIATE runtime checks:',checks
contains
subroutine parse(text)
character(*),intent(in)::text
d=diagnostic_t();call parse_subset(text,p,d)
if(d%code/=0)then
 print *,n,d%message;error stop 'ASSOCIATE test parse'
end if
end subroutine
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,n,label
 if(allocated(d%message))print *,d%message
 error stop 'ASSOCIATE runtime test failure'
end if
checks=checks+1
end subroutine
end program
