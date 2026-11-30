! SPDX-License-Identifier: MIT
program test_spread_runtime
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime,only:execute_program
implicit none
character(*),parameter::nl=new_line('a')
type(program_t)::p,q
type(diagnostic_t)::d
character(:),allocatable::src,decl,body
integer::n,i,e,a,checks
logical::good
checks=0
 do n=1,11
 decl='integer::v(-1:0)=[4,7],axis=1,copies=3'//nl
 body='if(any(shape(spread(v,axis,copies))/=[3,2])) error stop 1'//nl// &
 'if(any(spread(v,axis,copies)/=reshape([4,4,4,7,7,7],[3,2]))) error stop 2'//nl
 good=.true.
 select case(n)
 case(2)
 body='axis=2'//nl//'if(any(shape(spread(v,axis,copies))/=[2,3])) error stop 1'//nl// &
 'if(any(spread(v,axis,copies)/=reshape([4,7,4,7,4,7],[2,3]))) error stop 2'//nl
 case(3)
 body='if(any(spread(8,1,3)/=[8,8,8])) error stop 1'//nl
 case(4)
 body='copies=0'//nl//'if(size(spread(v,axis,copies))/=0) error stop 1'//nl
 case(5)
 body='copies=-3'//nl//'if(size(spread(v,axis,copies))/=0) error stop 1'//nl
 case(6)
 body='axis=0'//nl//'print *,size(spread(v,axis,copies))'//nl;good=.false.
 case(7)
 body='axis=3'//nl//'print *,size(spread(v,axis,copies))'//nl;good=.false.
 case(8)
 decl='integer::v(0),axis=2'//nl//'integer(kind=8)::copies=huge(1_8)'//nl
 body='print *,size(spread(v,axis,copies))'//nl;good=.false.
 case(9)
 decl='integer::v(0),axis=2,copies=3'//nl
 body='if(any(shape(spread(v,axis,copies))/=[0,3])) error stop 1'//nl
 case(10)
 decl='real(kind=8)::v(2)=[1.5_8,2.5_8]'//nl
 body='if(any(spread(v,2,2)/=reshape([1.5_8,2.5_8,1.5_8,2.5_8],[2,2]))) error stop 1'//nl
 case(11)
 decl='logical::v(2)=[.true.,.false.]'//nl
 body='if(count(spread(v,1,3))/=3) error stop 1'//nl
 end select
 src='program p'//nl//decl//body//'end program'//nl
 call parse(src)
 call execute_program(p,d)
 call require((d%code==0).eqv.good,'runtime case')
 end do
 src='program p'//nl//'integer::v(2)=[4,7]'//nl//'print *,spread(v,1,3)'//nl//'end program'//nl
 call parse(src)
 e=0
 do i=1,p%ne
 if(p%expressions(i)%op=='spread')e=i
 end do
 call require(e>0,'SPREAD root')
 a=p%expressions(e)%args(1)
 do n=1,14
 q=p
 select case(n)
 case(1);q%expressions(e)%rank=1
 case(2);q%expressions(e)%typ=ty_real
 case(3);q%expressions(e)%real_kind=8
 case(4);q%expressions(e)%extent=6
 case(5);q%expressions(e)%dims=0
 case(6);q%expressions(e)%intrinsic_mask=7
 case(7);q%expressions(e)%args=[a,a]
 case(8);q%expressions(e)%args(1)=e
 case(9);q%expressions(e)%args(2)=q%ne+1
 case(10);q%expressions(e)%character_len=0
 case(11);q%expressions(e)%left=a
 case(12);q%expressions(a)%rank=2
 case(13);q%expressions(q%expressions(e)%args(2))%typ=ty_real
 case(14);q%expressions(q%expressions(e)%args(3))%rank=1
 end select
 d=diagnostic_t();call execute_program(q,d)
 call require(d%code/=0,'forged SPREAD rejection')
 end do
 print *,'PASS: SPREAD runtime checks:',checks
contains
subroutine parse(text)
character(*),intent(in)::text
d=diagnostic_t();call parse_subset(text,p,d)
if(d%code/=0)then
 print *,n,d%message;error stop 'SPREAD test parse'
end if
end subroutine
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,n,label
 if(allocated(d%message))print *,d%message
 error stop 'SPREAD runtime test failure'
end if
checks=checks+1
end subroutine
end program
