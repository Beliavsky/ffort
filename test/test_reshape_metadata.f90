program test_reshape_metadata
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,actual,shape
 integer::f,s,m,e,j,checks
 checks=0
 do f=1,3
 do s=1,3
 do m=0,6
 actual='a'
 if(f==2)actual='[a]'
 if(f==3)actual='[[a]]'
 shape='[2,2]'
 if(s==2)shape='sh'
 if(s==3)shape='[sh]'
 source='program p'//nl//'implicit none'//nl//'integer::a(2,2),sh(2)'//nl// &
  'a=1'//nl//'sh=[2,2]'//nl//'call sub(reshape(source='//actual//',shape='//shape//'))'//nl// &
  'contains'//nl//'subroutine sub(x)'//nl//'integer,intent(in)::x(:,:)'//nl// &
  'print *,x'//nl//'end subroutine'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'parse')
 e=0
 do j=1,p%ne
  if(p%expressions(j)%kind/=ex_call)cycle
  if(p%expressions(j)%op=='reshape')e=j
 end do
 call expect(e>0,'reshape root')
 select case(m)
 case(1);p%expressions(e)%rank=1
 case(2);p%expressions(e)%typ=ty_real
 case(3);p%expressions(e)%real_kind=8
 case(4);p%expressions(e)%args(1)=p%expressions(e)%args(2)
 case(5);p%expressions(e)%args(2)=p%expressions(e)%args(1)
 case(6);p%expressions(e)%rank=3
 end select
 call verify_frontend(source,p,d)
 call expect((d%code==0).eqv.(m==0),'strict metadata/source binding')
 end do
 end do
 end do
 print '(a,i0,a)','PASS ',checks,' reshape metadata checks'
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
  print *,label,f,s,m,d%code
  if(allocated(d%message))print *,d%message
  error stop 1
 end if
 end subroutine
end program
