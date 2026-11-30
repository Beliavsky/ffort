program test_reshape_rank3
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:evaluate_constant_array,evaluate_constant,execute_program
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 type(value_t),allocatable::values(:)
 type(value_t)::v
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,expr
 character(100)::txt
 integer::checks,i,j,k,r,e,root,m,mode,ord(3),dims(3),perm(3,6),c(3),n,stride,want,a
 checks=0;dims=[2,3,2]
 perm=reshape([1,2,3,1,3,2,2,1,3,2,3,1,3,1,2,3,2,1],[3,6])
 do k=1,6
  ord=perm(:,k)
  write(txt,'(a,i0,a,i0,a,i0,a)')'reshape([1,2,3,4,5],[2,3,2],pad=[6,7,8],order=[',ord(1),',',ord(2),',',ord(3),'])'
  source='program p'//nl//'print *,'//trim(txt)//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'permutation parse')
  root=p%code(1)%items(1)
  call evaluate_constant_array(p,root,values,d);call expect(d%code==0,'permutation evaluation')
  call expect(size(values)==12,'result extent')
  do i=0,11
   c=[mod(i,2),mod(i/2,3),i/6];n=0;stride=1
   do j=1,3
    n=n+c(ord(j))*stride
    stride=stride*dims(ord(j))
   end do
   want=n+1;if(want>5)want=6+mod(want-6,3)
   call expect(values(i+1)%i==want,'exact ORDER/PAD oracle')
  end do
 end do
 do mode=1,4
 do m=0,31
  expr='reshape([1,2,3,4],[2,1,2],pad=[5],order=[3,2,1])'
  if(mode==2)expr='kind('//expr//')'
  if(mode==3)expr='shape('//expr//')'
  if(mode==4)expr='shape(reshape([1,2,3,4],[0,1,2],pad=[5],order=[3,2,1]))'
  source='program p'//nl//'print *,'//expr//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'mutation parse')
  root=p%code(1)%items(1);e=0
  do j=1,p%ne
   if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='reshape')e=j
  end do
  call expect(e>0,'root')
  a=p%expressions(e)%args(1)
  select case(m)
  case(1);p%expressions(e)%rank=4
  case(2);p%expressions(e)%dims(3)=1
  case(3);p%expressions(e)%extent=4
  case(4);p%expressions(e)%typ=ty_real
  case(5);p%expressions(e)%real_kind=8
  case(6);p%expressions(e)%args(1)=e
  case(7);p%expressions(e)%args(2)=e
  case(8);p%expressions(e)%args(3)=e
  case(9);p%expressions(e)%args(4)=e
  case(10);p%expressions(e)%intrinsic_mask=3
  case(11);p%expressions(e)%left=a
  case(12);p%expressions(e)%value%i=4
  case(13);p%expressions(e)%value%s='hidden'
  case(14);p%expressions(e)%character_len=1
  case(15);p%expressions(e)%triplet(2)=.true.
  case(16);p%expressions(e)%args(1)=0
  case(17);p%expressions(e)%args(2)=p%ne+1
  case(18);deallocate(p%expressions(e)%args)
  case(19);block
   integer::args(4)
   args=p%expressions(e)%args
   deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:3));p%expressions(e)%args=args
   end block
  case(20);p%expressions(a)%rank=4
  case(21);p%expressions(p%expressions(e)%args(2))%rank=2
  case(22);p%expressions(p%expressions(e)%args(2))%real_kind=16
  case(23);p%expressions(p%expressions(e)%args(3))%typ=ty_real
  case(24);p%expressions(p%expressions(e)%args(4))%rank=0
  case(25);p%expressions(e)%constructor_owner=1
  case(26);p%expressions(e)%right3=a
  case(27);p%expressions(e)%value%real_kind=8
  case(28:31)
   j=p%expressions(e)%args(m-27)
   p%expressions(j)%args(1)=e
  end select
  if(mode==2)then
   call evaluate_constant(p,root,v,d)
  else
   call evaluate_constant_array(p,root,values,d)
  end if
  call expect((d%code==0).eqv.(m==0),'runtime mutation')
  d=diagnostic_t();call verify_frontend(source,p,d)
  call expect((d%code==0).eqv.(m==0),'adapter mutation')
 end do
 end do
 ! Declared rank-three shape caches must agree even under value-free inquiries.
 do mode=1,2
 do m=0,3
  expr='kind(reshape(a,[2,1,2]))'
  if(mode==2)expr='shape(reshape(a,[2,1,2]))'
  source='program p'//nl//'integer::a(2,1,2)'//nl//'print *,'//expr//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'variable parse')
  root=p%code(1)%items(1);e=0
  do j=1,p%ne
   if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='reshape')e=j
  end do
  a=p%expressions(e)%args(1)
  select case(m)
  case(1);p%expressions(a)%dims(3)=3
  case(2);p%expressions(a)%extent=5
  case(3);p%symbols(p%expressions(a)%symbol)%upper_bound3=3
  end select
  call execute_program(p,d)
  call expect((d%code==0).eqv.(m==0),'variable cache runtime')
  d=diagnostic_t();call verify_frontend(source,p,d)
  call expect((d%code==0).eqv.(m==0),'variable cache adapter')
 end do
 end do
 ! Expanded DAG work is aggregate; valid sharing remains allowed.
 source='program p'//nl//'print *,reshape([1,2,3,4],[2,1,2])'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'DAG parse')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 do j=1,2
  i=p%ne+1;p%ne=i
  p%expressions(i)=expr_t(kind=ex_binary,op='+',typ=ty_integer,rank=1,extent=4_int64,left=a,right=a)
  a=i
 end do
 i=p%ne+1;p%ne=i;p%expressions(i)=p%expressions(e);p%expressions(i)%args(1)=a
 call expect(valid_reshape_header(p,i),'small shared DAG')
 do j=1,16
  i=p%ne+1;p%ne=i
  p%expressions(i)=expr_t(kind=ex_binary,op='+',typ=ty_integer,rank=1,extent=4_int64,left=a,right=a)
  a=i
 end do
 i=p%ne+1;p%ne=i;p%expressions(i)=p%expressions(e);p%expressions(i)%args(1)=a
 call expect(.not.valid_reshape_header(p,i),'expanded shared DAG cap')
 call parse_subset(source,p,d);call expect(d%code==0,'depth parse')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 do j=1,257
  i=p%ne+1;p%ne=i
  p%expressions(i)=expr_t(kind=ex_unary,op='+',typ=ty_integer,rank=1,extent=4_int64,left=a)
  a=i
 end do
 i=p%ne+1;p%ne=i;p%expressions(i)=p%expressions(e);p%expressions(i)%args(1)=a
 call expect(.not.valid_reshape_header(p,i),'depth cap')
 print '(a,i0,a)','PASS ',checks,' rank3 RESHAPE native checks'
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,label,mode,m,k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
