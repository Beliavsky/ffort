! SPDX-License-Identifier: MIT
program test_bit_counts
use,intrinsic::iso_fortran_env,only:int64,int32
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
character(*),parameter::nl=new_line('a')
character(8),parameter::names(4)=[character(8)::'shiftl','shifta','popcnt','poppar']
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(:),allocatable::source,expr,decl
integer::checks,name,form,mutation,e,a,b,s,j,k,n,q
integer(int64)::expected,remaining,pattern
character(16)::hex
integer::bitcase
checks=0
! All metadata guards also run below KIND and zero-sized outer expressions.
do name=1,4
 do form=1,3
  n=2;if(form==3)n=0
  decl='integer(8)::a('//itoa(n)//')'//nl//'a=1_8'//nl
  expr=trim(names(name))//'(a'
  if(name<=2)expr=expr//',1_4'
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
   case(42);p%expressions(e)%real_kind=merge(4,8,name<=2)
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
    q=merge(8,4,name<=2)
    call expect(v%i==q,'result kind')
   end if
  end do
 end do
end do
! SHIFT argument must be checked even under KIND or empty-result paths.
do form=1,3
 n=2;if(form==3)n=0
 expr='shifta(a,4_8)'
 if(form==2)expr='kind('//expr//')'
 source='program p'//nl//'integer(8)::a('//itoa(n)//')'//nl//'a=17_8'//nl//'print *,'//expr//nl//'end program'
 do mutation=1,9
  call parse_subset(source,p,d);call expect(d%code==0,'SHIFT mutation parse')
  do j=1,p%ne
   if(p%expressions(j)%op=='shifta')e=j
  end do
  b=p%expressions(e)%args(2)
  select case(mutation)
  case(1);p%expressions(b)%typ=ty_real
  case(2);p%expressions(b)%real_kind=16
  case(3);p%expressions(b)%rank=4
  case(4);p%expressions(b)%character_len=0
  case(5);p%expressions(b)%extent=-2
  case(6);p%expressions(e)%args(2)=e
  case(7);p%expressions(b)%kind=ex_unary;p%expressions(b)%op='+';p%expressions(b)%left=b
  case(8);p%expressions(b)%value%real_kind=4
  case(9);p%expressions(b)%value%tag=ty_real
  end select
  call verify_frontend(source,p,d);call expect(d%code/=0,'SHIFT adapter guard')
  d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
  call expect(d%code/=0,'SHIFT runtime metadata guard')
 end do
end do
! Indirect cycles in each reachable operand slot reject under KIND.
do name=1,4
 do mutation=1,merge(2,1,name<=2)
  if(mutation==1)then
   expr=trim(names(name))//'(1_8+0_8'
   if(name<=2)expr=expr//',1_8'
  else
   expr=trim(names(name))//'(3_8,1_8+0_8'
  end if
  expr=expr//')'
  source='program p'//nl//'print *,kind('//expr//')'//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'indirect cycle parse')
  do j=1,p%ne
   if(p%expressions(j)%op==trim(names(name)))e=j
  end do
  a=p%expressions(e)%args(mutation);b=p%expressions(a)%left
  p%expressions(b)%kind=ex_unary;p%expressions(b)%op='+'
  p%expressions(b)%value=value_t();p%expressions(b)%left=a
  call verify_frontend(source,p,d);call expect(d%code/=0,'indirect cycle adapter')
  d=diagnostic_t();call execute_program(p,d);call expect(d%code/=0,'indirect cycle runtime')
 end do
end do
! Reordered formal arguments retain their source identities.
do name=1,2
 source='program p'//nl//'print *,'//trim(names(name))//'(shift=1_8,i=3_8)'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'keyword parse')
 call verify_frontend(source,p,d);call expect(d%code==0,'keyword baseline')
 e=p%code(1)%items(1);p%expressions(e)%args=p%expressions(e)%args([2,1])
 call verify_frontend(source,p,d);call expect(d%code/=0,'keyword swapped association rejected')
end do
do q=4,8,4
 do bitcase=1,8
  select case(bitcase)
  case(1);pattern=0
  case(2);pattern=1
  case(3);pattern=-1
  case(4);pattern=2
  case(5);pattern=ibset(0_int64,8*q-1)
  case(6);pattern=not(ibset(0_int64,8*q-1))
  case(7);pattern=int(z'5555555555555555',int64)
  case(8);pattern=int(z'aaaaaaaaaaaaaaaa',int64)
  end select
  if(q==4)pattern=int(int(pattern,int32),int64)
  write(hex,'(z16.16)')pattern
  decl="int(z'"//hex//"',"//itoa(q)//")"
  do name=1,4
   if(name>=3)then
    if(q==4)then
     expected=popcnt(int(pattern,int32))
    else
     expected=popcnt(pattern)
    end if
    if(name==4)expected=modulo(expected,2_int64)
    call value_oracle(trim(names(name))//'('//decl//')',4,expected)
    cycle
   end if
   do n=0,8*q
    if(n==0)then
     expected=pattern
    else if(n==8*q)then
     expected=0
     if(name==2.and.pattern<0)expected=-1
    else if(q==4)then
     if(name==1)expected=int(shiftl(int(pattern,int32),n),int64)
     if(name==2)expected=int(shifta(int(pattern,int32),n),int64)
    else
     if(name==1)expected=shiftl(pattern,n)
     if(name==2)expected=shifta(pattern,n)
    end if
    call value_oracle(trim(names(name))//'('//decl//','//itoa(n)//'_8)',q,expected)
   end do
  end do
 end do
end do
write(*,'(a,i0,a)')'PASS: ',checks,' shift/population public-IR/value checks'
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
 if(any(p%expressions(ii)%op==names))idx=ii
enddo
call expect(idx>0,'oracle occurrence')
call evaluate_constant(p,idx,v,d);call expect(d%code==0,'oracle evaluate')
call expect(v%tag==ty_integer.and.v%real_kind==wanted_kind.and.v%i==wanted,'exact value and kind')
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
