! SPDX-License-Identifier: MIT
program test_integer_shifts
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
character(*),parameter::nl=new_line('a')
character(8),parameter::names(2)=[character(8)::'ishft','ishftc']
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(:),allocatable::source,expr,decl
integer::checks,name,form,mutation,e,a,b,s,j,k,n,q
integer(int64)::expected,remaining
checks=0
! All metadata guards also run below KIND and zero-sized outer expressions.
do name=1,2
 do form=1,3
  n=2;if(form==3)n=0
  decl='integer(8)::a('//itoa(n)//')'//nl//'a=1_8'//nl
  expr=trim(names(name))//'(a'
  expr=expr//',1_4'
  if(name==2)expr=expr//',32_8'
  expr=expr//')'
  if(form==2)expr='kind('//expr//')'
  source='program p'//nl//'implicit none'//nl//decl//'print *,'//expr//nl//'end program'
  do mutation=0,43
   call parse_subset(source,p,d);call expect(d%code==0,'baseline parse')
   e=0
   do j=1,p%ne
    if(p%expressions(j)%op==trim(names(name)))e=j
   end do
   call expect(e>0,'intrinsic occurrence')
   a=p%expressions(e)%args(1);s=p%expressions(a)%symbol
   b=a;if(size(p%expressions(e)%args)>=2)b=p%expressions(e)%args(2)
   select case(mutation)
   case(1);p%expressions(e)%typ=ty_real
   case(2);p%expressions(e)%real_kind=16
   case(3);p%expressions(e)%rank=4
   case(4);p%expressions(e)%extent=99
   case(5);p%expressions(e)%dims=[1_int64,2_int64,3_int64]
   case(6);p%expressions(e)%intrinsic_mask=1
   case(7);p%expressions(e)%args=[integer::]
   case(8);p%expressions(e)%args=[a,a,a,a]
   case(9);deallocate(p%expressions(e)%args)
   case(10);p%expressions(e)%args(1)=0
   case(11);p%expressions(e)%args(1)=p%ne+1
   case(12);p%expressions(e)%args(1)=e
   case(13);p%expressions(a)%typ=ty_real
   case(14);p%expressions(a)%real_kind=16
   case(15);p%expressions(a)%rank=4
   case(16);p%expressions(a)%extent=99
   case(17);p%expressions(a)%character_len=0
   case(18);p%expressions(e)%character_len=0
   case(19);p%expressions(e)%left=a
   case(20);p%expressions(e)%right=a
   case(21);p%expressions(e)%symbol=s
   case(22);p%expressions(e)%length_expr=a
   case(23);p%expressions(e)%constructor_kind_expr=a
   case(24);p%expressions(e)%triplet(2)=.true.
   case(25);p%expressions(e)%constructor_owner=1
   case(26);p%expressions(e)%generic_id=1
   case(27);p%expressions(e)%bound_type=1
   case(28);p%expressions(e)%bound_binding=1
   case(29);p%expressions(e)%stride2=a
   case(30);p%expressions(e)%left3=a
   case(31);p%expressions(e)%third=a
   case(32);p%expressions(a)%dims=[1_int64,0_int64,0_int64]
   case(33);p%expressions(b)%character_len=0
   case(34);p%symbols(s)%real_kind=4
   case(35);p%symbols(s)%typ=ty_real
   case(36);p%symbols(s)%rank=2
   case(37);p%expressions(e)%stride=a
   case(38);p%expressions(e)%right3=a
   case(39);p%expressions(e)%stride3=a
   case(40);p%expressions(e)%triplet(1)=.false.
   case(41);p%expressions(a)%extent=-2_int64
   case(42);p%expressions(e)%real_kind=4
   case(43);p%expressions(a)%real_kind=4
   end select
   call verify_frontend(source,p,d)
   call expect((d%code==0).eqv.(mutation==0),'adapter metadata guard')
   d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
   call expect((d%code==0).eqv.(mutation==0),'runtime metadata guard')
   k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
   d=diagnostic_t();call evaluate_constant(p,k,v,d)
   call expect((d%code==0).eqv.(mutation==0),'KIND metadata guard')
   if(mutation==0)then
    q=8
    call expect(v%i==q,'result kind')
   end if
  end do
 end do
end do
! Third argument must be checked even under KIND or empty-result paths.
do form=1,3
 n=2;if(form==3)n=0
 expr='ishftc(a,1_4,4_8)'
 if(form==2)expr='kind('//expr//')'
 source='program p'//nl//'integer(8)::a('//itoa(n)//')'//nl//'a=17_8'//nl//'print *,'//expr//nl//'end program'
 do mutation=1,9
  call parse_subset(source,p,d);call expect(d%code==0,'SIZE mutation parse')
  do j=1,p%ne
   if(p%expressions(j)%op=='ishftc')e=j
  end do
  b=p%expressions(e)%args(3)
  select case(mutation)
  case(1);p%expressions(b)%typ=ty_real
  case(2);p%expressions(b)%real_kind=16
  case(3);p%expressions(b)%rank=4
  case(4);p%expressions(b)%character_len=0
  case(5);p%expressions(b)%extent=-2
  case(6);p%expressions(e)%args(3)=e
  case(7);p%expressions(b)%kind=ex_unary;p%expressions(b)%op='+';p%expressions(b)%left=b
  case(8);p%expressions(b)%value%real_kind=4
  case(9);p%expressions(b)%value%tag=ty_real
  end select
  call verify_frontend(source,p,d);call expect(d%code/=0,'SIZE adapter guard')
  d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
  call expect(d%code/=0,'SIZE runtime metadata guard')
 end do
end do
! Each named formal remains bound to its actual source expression.
source='program p'//nl//'print *,ishftc(size=4_8,shift=-1_4,i=17_8)'//nl//'end program'
do mutation=0,3
 call parse_subset(source,p,d);call expect(d%code==0,'keyword parse')
 do j=1,p%ne
  if(p%expressions(j)%op=='ishftc')e=j
 end do
 if(mutation>0)then
  a=p%expressions(e)%args(mutation)
  p%expressions(e)%args(mutation)=p%expressions(e)%args(mod(mutation,3)+1)
 endif
 call verify_frontend(source,p,d)
 call expect((d%code==0).eqv.(mutation==0),'exact named formal binding')
end do
! Closed-form checks avoid using the same host shift to construct expectations.
do q=4,8,4
 call value_oracle('ishft(-1_'//itoa(q)//',0)',q,-1_int64)
 call value_oracle('ishft(-1_'//itoa(q)//','//itoa(8*q)//')',q,0_int64)
 call value_oracle('ishft(-1_'//itoa(q)//',-'//itoa(8*q)//')',q,0_int64)
 do n=0,8*q-2
  call value_oracle('ishft(1_'//itoa(q)//','//itoa(n)//')',q,2_int64**n)
 end do
 call value_oracle('ishftc(17_'//itoa(q)//',1_8,4_8)',q,18_int64)
 call value_oracle('ishftc(17_'//itoa(q)//',-1_8,4_8)',q,24_int64)
 call value_oracle('ishftc(-1_'//itoa(q)//',1_8,4_8)',q,-1_int64)
 call value_oracle('ishftc(17_'//itoa(q)//',4_8,4_8)',q,17_int64)
end do
write(*,'(a,i0,a)')'PASS: ',checks,' ISHFT/ISHFTC public-IR and closed-form checks'
contains
subroutine value_oracle(expression,wanted_kind,wanted)
character(*),intent(in)::expression
integer,intent(in)::wanted_kind
integer(int64),intent(in)::wanted
integer::idx,ii
source='program p'//nl//'print *,'//expression//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'oracle parse')
call verify_frontend(source,p,d);call expect(d%code==0,'oracle adapter')
idx=0
do ii=1,p%ne
 if(p%expressions(ii)%op=='ishft'.or.p%expressions(ii)%op=='ishftc')idx=ii
enddo
call expect(idx>0,'oracle occurrence')
call evaluate_constant(p,idx,v,d);call expect(d%code==0,'oracle evaluate')
call expect(v%tag==ty_integer.and.v%real_kind==wanted_kind.and.v%i==wanted,'independent exact value and kind')
end subroutine
subroutine expect(condition,label)
logical,intent(in)::condition
character(*),intent(in)::label
if(.not.condition)then
 print *,trim(label),d%code
 if(allocated(d%message))print *,d%message
 error stop 1
endif
checks=checks+1
end subroutine
function itoa(i) result(text)
integer,intent(in)::i
character(:),allocatable::text
character(40)::buffer
write(buffer,'(i0)')i
text=trim(buffer)
end function
end program
