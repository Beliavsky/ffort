program test_boz_int
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:evaluate_constant,execute_program
implicit none
character(*),parameter::nl=new_line('a')
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(:),allocatable::source,expr
integer::checks,form,mutation,e,k,a,s,j,root,zero,prev,outer,n
integer(int64)::bits
checks=0
 do form=1,3
  expr="int(z'ffffffffffffffff',kind=k)"
  if(form==2)expr='kind('//expr//')'
  if(form==3)expr='dshiftr(zero,'//expr//',0)'
  source='program p'//nl//'integer,parameter::k=8'//nl//'integer(8)::zero(0)'//nl//'print *,'//expr//nl//'end program'
  do mutation=0,29
   call parse_subset(source,p,d);call expect(d%code==0,'parse baseline')
   e=0
   do j=1,p%ne
    if(p%expressions(j)%kind==ex_boz_int)e=j
   end do
   call expect(e>0,'BOZ occurrence');a=p%expressions(e)%args(1);s=p%expressions(a)%symbol
   select case(mutation)
   case(1);p%expressions(e)%typ=ty_real
   case(2);p%expressions(e)%real_kind=4
   case(3);p%expressions(e)%rank=1
   case(4);p%expressions(e)%extent=1
   case(5);p%expressions(e)%dims=1
   case(6);p%expressions(e)%value%i=0
   case(7);p%expressions(e)%value%s="z'10000000000000000'"
   case(8);p%expressions(e)%value%s="x'ffffffffffffffff'"
   case(9);p%expressions(e)%value%s="'ffffffffffffffff'z"
   case(10);p%expressions(e)%value%tag=ty_real
   case(11);p%expressions(e)%value%real_kind=4
   case(12);p%expressions(e)%value%r=1d0
   case(13);p%expressions(e)%value%l=.true.
   case(14);allocate(p%expressions(e)%value%record)
   case(15);p%expressions(e)%left=a
   case(16);p%expressions(e)%symbol=s
   case(17);p%expressions(e)%op='real'
   case(18);p%expressions(e)%intrinsic_mask=0
   case(19);p%expressions(e)%args=[a,a]
   case(20);p%expressions(e)%args=[e]
   case(21);p%expressions(e)%args=[p%ne+1]
   case(22);p%expressions(e)%args=[0]
   case(23);deallocate(p%expressions(e)%args)
   case(24)
    deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
   case(25);p%expressions(e)%constructor_kind_expr=a
   case(26);p%symbols(s)%constant_value%i=4
   case(27);p%expressions(p%symbols(s)%initializer_expr)%value%i=4
   case(28);p%symbols(s)%initializer_expr=a
   case(29);p%expressions(e)%value%s="z'gg'"
   end select
   call verify_frontend(source,p,d);call expect((d%code==0).eqv.(mutation==0),'adapter mutation')
   d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
   call expect((d%code==0).eqv.(mutation==0),'runtime mutation')
   k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
   d=diagnostic_t();call evaluate_constant(p,k,v,d)
   call expect((d%code==0).eqv.(mutation==0),'KIND mutation')
  end do
 end do
 call expect(decode_boz_int("z'ffffffffffffffff'",8,bits),'decode64');call expect(bits==-1,'sign64')
 call expect(decode_boz_int("z'1234567880000000'",4,bits),'truncate32');call expect(bits==-2147483648_int64,'sign32')
 call expect(decode_boz_int("o'1777777777777777777777'",8,bits),'octal64');call expect(bits==-1,'octal sign')
 call expect(.not.decode_boz_int("o'2777777777777777777777'",8,bits),'octal overwide')
 call expect(decode_boz_int("b'"//repeat('0',1024)//"1'",8,bits),'leading zeros');call expect(bits==1,'leading zero bits')
 ! Shared graph expanded work is bounded, not merely unique-node count.
 do n=5,7,2
  call parse_subset('program p'//nl//"print *,int(z'ff',8)"//nl//'end program',p,d)
  call expect(d%code==0,'shared graph parse');outer=p%code(1)%items(1)
  e=p%ne+1;p%ne=e;p%expressions(e)=expr_t(kind=ex_literal,typ=ty_integer,value=value_t(tag=ty_integer,i=0_int64))
  zero=e;prev=zero
  do j=1,n
   e=p%ne+1;p%ne=e;p%expressions(e)=expr_t(kind=ex_binary,typ=ty_integer,op='+',left=prev,right=prev);prev=e
  end do
  a=p%expressions(outer)%args(1)
  root=p%ne+1;p%ne=root;p%expressions(root)=expr_t(kind=ex_binary,typ=ty_integer,op='+',left=prev,right=a)
  e=p%ne+1;p%ne=e;p%expressions(e)=p%expressions(outer);p%expressions(e)%args=[root]
  call expect(valid_boz_kind_selector(p,root).eqv.(n==5),'expanded work bound')
  call evaluate_constant(p,e,v,d);call expect((d%code==0).eqv.(n==5),'shared graph evaluation bound')
 end do
 ! Direct and inquiry-wrapped nested BOZ selectors reject before recursion.
 call parse_subset('program p'//nl//"print *,int(z'8'),int(z'ff',8)"//nl//'end program',p,d)
 call expect(d%code==0,'nested mutation parse');a=p%code(1)%items(1);e=p%code(1)%items(2)
 p%expressions(e)%args=[a]
 call expect(.not.valid_boz_int(p,e),'nested selector rejected')
 k=e-1;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[a]);p%expressions(e)%args=[k]
 call expect(.not.valid_boz_int(p,e),'inquiry-wrapped nested rejected')
 ! Restricted selectors: scalar intrinsic/arithmetic is allowed; subobjects,
 ! procedures and hidden PARAMETER dependencies are deliberately excluded.
 do j=1,6
  select case(j)
  case(1);expr="int(z'ff',kind=4+abs(4))"
  case(2);expr="int(z'ff',kind=kind(1_8))"
  case(3);expr="int(z'ff',kind=a(1))"
  case(4);expr="int(z'ff',kind=sum(a))"
  case(5);expr="int(z'ff',kind=kind(a))"
  case(6);expr="int(z'ff',kind=k)"
  end select
  source='program p'//nl//'integer,parameter::a(1)=[8]'//nl// &
    "integer,parameter::k=int(z'8')"//nl//'print *,'//expr//nl//'end program'
  call parse_subset(source,p,d)
  call expect((d%code==0).eqv.(j<=2),'selector source subset')
 end do
 call parse_subset('program p'//nl//"print *,int(z'ff',8)"//nl//'end program',p,d)
 call expect(d%code==0,'selector node mutation baseline')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 p%expressions(a)%kind=ex_user_call
 call expect(.not.valid_boz_kind_selector(p,a),'procedure selector rejected')
 p%expressions(a)%kind=ex_element
 call expect(.not.valid_boz_kind_selector(p,a),'subobject selector rejected')
 p%expressions(a)%kind=ex_literal;p%expressions(a)%rank=1
 call expect(.not.valid_boz_kind_selector(p,a),'array selector rejected')
 write(*,'(a,i0)')'PASS BOZ INT assertions: ',checks
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,form,mutation,label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
