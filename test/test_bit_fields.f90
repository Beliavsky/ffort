! SPDX-License-Identifier: MIT
program test_bit_fields
use,intrinsic::iso_fortran_env,only:int64,int32
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
character(*),parameter::nl=new_line('a')
character(8),parameter::names(3)=[character(8)::'ibset','ibclr','ibits']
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
do name=1,3
 do form=1,3
  n=2;if(form==3)n=0
  decl='integer(8)::a('//itoa(n)//')'//nl//'a=1_8'//nl
  expr=trim(names(name))//'(a'
  expr=expr//',1_4'
  if(name==3)expr=expr//',2_8'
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
   case(42);p%expressions(e)%real_kind=4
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
    q=8
    call expect(v%i==q,'result kind')
   end if
  end do
 end do
end do
! Both control slots carry independent kinds and must be structurally valid.
do form=1,3
 n=2;if(form==3)n=0
 decl='integer(8)::a('//itoa(n)//')'//nl//'a=1_8'//nl
 expr='ibits(a,1_8,2_4)'
 if(form==2)expr='kind('//expr//')'
 source='program p'//nl//'implicit none'//nl//decl//'print *,'//expr//nl//'end program'
 do q=2,3
  do mutation=1,9
   call parse_subset(source,p,d);call expect(d%code==0,'control parse')
   do j=1,p%ne
    if(p%expressions(j)%op=='ibits')e=j
   end do
   b=p%expressions(e)%args(q)
   select case(mutation)
   case(1);p%expressions(b)%typ=ty_real
   case(2);p%expressions(b)%real_kind=16
   case(3);p%expressions(b)%value%tag=ty_real
   case(4);p%expressions(b)%value%real_kind=16
   case(5);p%expressions(e)%args(q)=e
   case(6);p%expressions(e)%args(q)=p%ne+1
   case(7);p%expressions(b)%rank=1
   case(8);p%expressions(b)%kind=ex_unary;p%expressions(b)%op='+';p%expressions(b)%left=e
   case(9);p%expressions(b)%dims=1_int64
   end select
   call verify_frontend(source,p,d);call expect(d%code/=0,'control adapter')
   d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
   call expect(d%code/=0,'control runtime')
   if(.true.)then
    k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
    d=diagnostic_t();call evaluate_constant(p,k,v,d)
    call expect(d%code/=0,'control KIND')
   end if
  end do
 end do
end do
! ARRAY-side indirect cycle and exact same-kind keyword identity.
source='program p'//nl//'integer(8)::a(2)'//nl//'a=1'//nl// &
       'print *,ibits(a,1,2)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'indirect I parse')
do j=1,p%ne
 if(p%expressions(j)%op=='ibits')e=j
end do
a=p%expressions(e)%args(1)
p%expressions(a)%kind=ex_unary;p%expressions(a)%op='+';p%expressions(a)%left=e
call verify_frontend(source,p,d);call expect(d%code/=0,'indirect I adapter')
d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
call expect(d%code/=0,'indirect I runtime')
k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
d=diagnostic_t();call evaluate_constant(p,k,v,d);call expect(d%code/=0,'indirect I KIND')
source='program p'//nl//'print *,ibits(len=2,pos=1,i=7)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'keyword swap parse')
do j=1,p%ne
 if(p%expressions(j)%op=='ibits')e=j
end do
a=p%expressions(e)%args(2);p%expressions(e)%args(2)=p%expressions(e)%args(3);p%expressions(e)%args(3)=a
call verify_frontend(source,p,d);call expect(d%code/=0,'same-kind keyword identity')
! Exhaustive legal POS/LEN pairs over signed input width.
do k=4,8,4
 do bitcase=1,4
  select case(bitcase)
  case(1);pattern=0_int64
  case(2);pattern=-1_int64
  case(3);pattern=1_int64
  case(4);pattern=-huge(0_int64)-1_int64;if(k==4)pattern=-2147483648_int64
  end select
  do j=0,8*k-1
   if(k==4)then
    expected=int(ibset(int(pattern,int32),j),int64)
   else
    expected=ibset(pattern,j)
   end if
   call oracle('ibset('//i64text(pattern)//'_'//itoa(k)//','//itoa(j)//'_8)',expected,k)
   if(k==4)then
    expected=int(ibclr(int(pattern,int32),j),int64)
   else
    expected=ibclr(pattern,j)
   end if
   call oracle('ibclr('//i64text(pattern)//'_'//itoa(k)//','//itoa(j)//'_4)',expected,k)
  end do
  do j=0,8*k
   do n=0,8*k-j
    if(k==4)then
     expected=int(ibits(int(pattern,int32),j,n),int64)
    else
     expected=ibits(pattern,j,n)
    end if
    call oracle('ibits('//i64text(pattern)//'_'//itoa(k)//','//itoa(j)//'_8,'//itoa(n)//'_4)',expected,k)
   end do
  end do
 end do
end do
print *, 'PASS bit field native checks:',checks
contains
function i64text(i) result(text)
integer(int64),intent(in)::i
character(:),allocatable::text
character(40)::buffer
! Parsing the minimum signed value uses a bounded subtraction expression.
if(i==-2147483648_int64)then
 text='(-2147483647_4-1_4)';return
endif
if(i==-huge(0_int64)-1_int64)then
 text='(-9223372036854775807_8-1_8)';return
endif
write(buffer,'(i0)')i
text=trim(buffer)
end function
subroutine oracle(expression,wanted,wanted_kind)
character(*),intent(in)::expression
integer(int64),intent(in)::wanted
integer,intent(in)::wanted_kind
integer::ii,idx
character(:),allocatable::src,ex
ex=expression
! Do not append a kind suffix to the parenthesized minimum-int64 expression.
do
 ii=index(ex,')_8')
 if(ii==0)ii=index(ex,')_4')
 if(ii==0)exit
 ex=ex(:ii)//ex(ii+3:)
end do
src='program p'//nl//'print *,'//ex//nl//'end program'
call parse_subset(src,p,d);call expect(d%code==0,'oracle parse')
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
