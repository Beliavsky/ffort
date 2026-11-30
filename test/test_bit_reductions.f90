! SPDX-License-Identifier: MIT
program test_bit_reductions
use,intrinsic::iso_fortran_env,only:int64,int32
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
character(*),parameter::nl=new_line('a')
character(8),parameter::names(3)=[character(8)::'iall','iany','iparity']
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
! DIM/MASK are validated structurally even when ARRAY has zero extent.
do name=1,3
 do form=1,3
  n=2;if(form==3)n=0
  decl='integer(8)::a('//itoa(n)//',2)'//nl//'integer::d'//nl// &
       'logical::m('//itoa(n)//',2)'//nl//'a=3_8;d=1;m=.true.'//nl
  expr=trim(names(name))//'(array=a,dim=d,mask=m)'
  if(form==2)expr='kind('//expr//')'
  source='program p'//nl//'implicit none'//nl//decl//'print *,'//expr//nl//'end program'
  do mutation=0,15
   call parse_subset(source,p,d);call expect(d%code==0,'DIM/MASK parse')
   do j=1,p%ne
    if(p%expressions(j)%op==trim(names(name)))e=j
   end do
   a=p%expressions(e)%args(1);b=p%expressions(e)%args(2);q=p%expressions(e)%args(3)
   select case(mutation)
   case(1);p%expressions(e)%args(2)=e
   case(2);p%expressions(e)%args(3)=e
   case(3);p%expressions(b)%typ=ty_real
   case(4);p%expressions(b)%real_kind=16
   case(5);p%expressions(q)%real_kind=8
   case(6);p%expressions(q)%rank=1
   case(7);p%expressions(q)%extent=99
   case(8);p%expressions(q)%dims=[2_int64,3_int64,1_int64]
   case(9);p%expressions(e)%args(2)=p%ne+1
   case(10);p%expressions(e)%args(3)=p%ne+1
   case(11);p%expressions(b)%kind=ex_unary;p%expressions(b)%op='+';p%expressions(b)%left=e
   case(12);p%expressions(q)%kind=ex_unary;p%expressions(q)%op='.not.';p%expressions(q)%left=e
   case(13);p%expressions(a)%kind=ex_unary;p%expressions(a)%op='+';p%expressions(a)%left=e
   case(14);p%expressions(e)%args=[a,q,b]
   case(15);p%expressions(e)%rank=0
   end select
   call verify_frontend(source,p,d)
   call expect((d%code==0).eqv.(mutation==0),'DIM/MASK adapter')
   d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
   call expect((d%code==0).eqv.(mutation==0),'DIM/MASK runtime')
   k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
   d=diagnostic_t();call evaluate_constant(p,k,v,d)
   call expect((d%code==0).eqv.(mutation==0),'DIM/MASK KIND')
  end do
 end do
end do
! Source binding must reject swapping same-type ARRAY operands.
source='program p'//nl//'integer::a(2),b(2)'//nl//'a=1;b=2'//nl// &
       'print *,iall(array=a),iall(array=b)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'binding parse')
a=0;b=0
do j=1,p%ne
 if(p%expressions(j)%op/='iall')cycle
 if(a==0)then
  a=j
 else
  b=j
 end if
end do
q=p%expressions(a)%args(1);p%expressions(a)%args(1)=p%expressions(b)%args(1)
p%expressions(b)%args(1)=q
call verify_frontend(source,p,d);call expect(d%code/=0,'same-type ARRAY source binding')
print *, 'PASS bit reduction native checks:',checks
contains
subroutine expect(condition,label)
logical,intent(in)::condition
character(*),intent(in)::label
if(.not.condition)then
 print *,trim(label),d%code,' name/form/mutation ',name,form,mutation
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
