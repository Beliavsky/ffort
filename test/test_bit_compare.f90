! SPDX-License-Identifier: MIT
program test_bit_compare
use,intrinsic::iso_fortran_env,only:int64,int32
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
character(*),parameter::nl=new_line('a')
character(8),parameter::names(4)=[character(8)::'bge','bgt','ble','blt']
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(:),allocatable::source,expr,decl
integer::checks,name,form,mutation,e,a,b,s,j,k,n,q
integer(int64)::expected,remaining,pattern
character(16)::hex
integer::bitcase,othercase,k2,leftkind,rightkind,slot
integer(int64)::leftvalue,rightvalue,u1,u2
logical::wanted
integer(int64),parameter::patterns(9)=[0_int64,1_int64,-1_int64,2147483647_int64,-2147483648_int64,1431655765_int64,-1431655766_int64,4294967295_int64,4294967296_int64]
checks=0
! All metadata guards also run below KIND and zero-sized outer expressions.
do name=1,4
 do form=1,3
  n=2;if(form==3)n=0
  decl='integer(8)::a('//itoa(n)//')'//nl//'a=1_8'//nl
  expr=trim(names(name))//'(a'
  expr=expr//',1_4'
  expr=expr//')'
  if(form==2)expr='kind('//expr//')'
  source='program p'//nl//'implicit none'//nl//decl//'print *,'//expr//nl//'end program'
  do mutation=0,51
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
   case(42);p%expressions(e)%real_kind=8
   case(43);p%expressions(a)%real_kind=4
   case(44);p%expressions(e)%value%i=1
   case(45);p%expressions(e)%value%s='hidden'
   case(46);allocate(p%expressions(e)%value%record)
   case(47);p%expressions(e)%value%real_kind=8
   case(48);p%expressions(e)%value%r=1d0
   case(49);p%expressions(e)%value%l=.true.
   case(50)
    deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
   case(51);p%expressions(e)%value%tag=ty_integer
   end select
   call verify_frontend(source,p,d)
   call expect((d%code==0).eqv.(mutation==0),'adapter metadata guard')
   d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
   call expect((d%code==0).eqv.(mutation==0),'runtime metadata guard')
   k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
   d=diagnostic_t();call evaluate_constant(p,k,v,d)
   call expect((d%code==0).eqv.(mutation==0),'KIND metadata guard')
   if(mutation==0)then
    q=4
    call expect(v%i==q,'result kind')
   end if
  end do
 end do
end do
! Every input slot must remain cycle-free even through a new unary node.
do slot=1,2
 do form=1,3
  n=2;if(form==3)n=0
  source='program p'//nl//'integer(8)::a('//itoa(n)//'),b('//itoa(n)//')'//nl// &
         'a=1;b=2'//nl//'print *,bge(a,b)'//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'indirect parse')
  do j=1,p%ne
   if(p%expressions(j)%op=='bge')e=j
  end do
  a=p%expressions(e)%args(slot)
  p%expressions(a)%kind=ex_unary;p%expressions(a)%op='+';p%expressions(a)%left=e
  call verify_frontend(source,p,d);call expect(d%code/=0,'indirect adapter')
  d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
  call expect(d%code/=0,'indirect runtime')
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
  d=diagnostic_t();call evaluate_constant(p,k,v,d);call expect(d%code/=0,'indirect KIND')
 end do
end do
! Same-type reordered source arguments may not silently exchange ownership.
source='program p'//nl//'print *,bgt(j=2,i=1)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'binding parse')
do j=1,p%ne
 if(p%expressions(j)%op=='bgt')e=j
end do
a=p%expressions(e)%args(1);p%expressions(e)%args(1)=p%expressions(e)%args(2);p%expressions(e)%args(2)=a
call verify_frontend(source,p,d);call expect(d%code/=0,'same-type keyword binding')
! Width-preserving comparison oracle over every kind pair and signed patterns.
do leftkind=4,8,4
 do rightkind=4,8,4
  do bitcase=1,size(patterns)
   if(leftkind==4.and.bitcase>7)cycle
   do othercase=1,size(patterns)
    if(rightkind==4.and.othercase>7)cycle
    leftvalue=patterns(bitcase);rightvalue=patterns(othercase)
    if(leftkind==8.and.bitcase==5)leftvalue=-huge(0_int64)-1_int64
    if(rightkind==8.and.othercase==5)rightvalue=-huge(0_int64)-1_int64
    u1=leftvalue;u2=rightvalue
    if(leftkind==4)u1=iand(u1,4294967295_int64)
    if(rightkind==4)u2=iand(u2,4294967295_int64)
    do name=1,4
     select case(name)
     case(1);wanted=bge(u1,u2)
     case(2);wanted=bgt(u1,u2)
     case(3);wanted=ble(u1,u2)
     case(4);wanted=blt(u1,u2)
     end select
     source='program p'//nl//'print *,'//trim(names(name))//'('//literal(leftvalue,leftkind)// &
            ','//literal(rightvalue,rightkind)//')'//nl//'end program'
     call parse_subset(source,p,d);call expect(d%code==0,'oracle parse')
     do j=1,p%ne
      if(p%expressions(j)%op==trim(names(name)))e=j
     end do
     call evaluate_constant(p,e,v,d);call expect(d%code==0,'oracle evaluate')
     call expect(v%tag==ty_logical.and.v%real_kind==4,'logical result kind')
     call expect(v%l.eqv.wanted,'exact width comparison')
    end do
   end do
  end do
 end do
end do
print *, 'PASS bit comparison native checks:',checks
contains
function literal(i,k) result(text)
integer(int64),intent(in)::i
integer,intent(in)::k
character(:),allocatable::text
character(40)::buffer
if(i==-huge(0_int64)-1_int64)then
 text='(-9223372036854775807_8-1_8)';return
endif
if(i==-2147483648_int64.and.k==4)then
 text='(-2147483647_4-1_4)';return
endif
write(buffer,'(i0)')i
text=trim(buffer)//'_'//itoa(k)
end function
subroutine expect(condition,label)
logical,intent(in)::condition
character(*),intent(in)::label
if(.not.condition)then
 print *,trim(label),d%code,name,form,mutation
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
