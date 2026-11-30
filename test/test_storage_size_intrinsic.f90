program test_storage_size_intrinsic
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,evaluate_constant
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 type(value_t)::v
 character(*),parameter::nl=new_line('a')
 character(30),parameter::decls(6)=[character(30)::'integer','integer(8)','real','real(8)','logical','character(7)']
 integer,parameter::bits(6)=[32,64,32,64,32,56]
 character(:),allocatable::source,decl,expr
 integer::t,f,m,e,a,k,j,checks
 checks=0
 do t=1,6
 do f=1,3
 do m=0,36
  decl=trim(decls(t))//'::a';if(f==3)decl=decl//'(0,2,3)'
  expr='storage_size(a)';if(f==2)expr='kind(storage_size(a,8))'
  source='program p'//nl//'implicit none'//nl//decl//nl//'print *,'//expr//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'parse')
  e=0
  do j=1,p%ne
   if(p%expressions(j)%op=='storage_size')e=j
  end do
  call expect(e>0,'find inquiry');a=p%expressions(e)%args(1)
  select case(m)
  case(1);p%expressions(e)%typ=ty_real
  case(2);p%expressions(e)%real_kind=16
  case(3);p%expressions(e)%rank=1
  case(4);p%expressions(e)%extent=1
  case(5);p%expressions(e)%dims=1
  case(6);p%expressions(e)%intrinsic_mask=1
  case(7);p%expressions(e)%args=[integer::]
  case(8);p%expressions(e)%args=[a,a,a]
  case(9);deallocate(p%expressions(e)%args)
  case(10);p%expressions(e)%args(1)=0
  case(11);p%expressions(e)%args(1)=p%ne+1
  case(12);p%expressions(e)%args(1)=e
  case(13);p%expressions(a)%typ=ty_derived_base+1
  case(14);p%expressions(a)%real_kind=16
  case(15);p%expressions(a)%rank=4
  case(16);p%symbols(p%expressions(a)%symbol)%typ=ty_derived_base+1
  case(17);p%expressions(a)%extent=99
  case(18);p%expressions(a)%dims=9
  case(19);p%expressions(e)%real_kind=12-p%expressions(e)%real_kind
  case(20);p%expressions(e)%left=a
  case(21);p%expressions(e)%character_len=9
  case(22);p%expressions(e)%length_expr=a
  case(23);p%expressions(e)%generic_id=1
  case(24);p%expressions(e)%value%tag=ty_real
  case(25);p%expressions(e)%third=a
  case(26);p%expressions(e)%value%real_kind=8
  case(27);p%expressions(e)%value%i=1
  case(28);p%expressions(e)%value%r=1d0
  case(29);p%expressions(e)%value%l=.true.
  case(30);p%expressions(e)%value%s='hidden'
  case(31);allocate(p%expressions(e)%value%record)
  case(32);p%expressions(e)%constructor_owner=1
  case(33);p%expressions(e)%bound_type=1
  case(34);p%expressions(e)%right3=a
  case(35);p%expressions(e)%triplet(1)=.false.
  case(36);p%expressions(a)%character_len=99
  end select
  call verify_frontend(source,p,d);call expect((d%code==0).eqv.(m==0),'adapter')
  d=diagnostic_t();call execute_program(p,d);call expect((d%code==0).eqv.(m==0),'runtime')
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
  d=diagnostic_t();call evaluate_constant(p,k,v,d);call expect((d%code==0).eqv.(m==0),'KIND')
 end do
 end do
 end do
 do t=1,6
  source='program p'//nl//trim(decls(t))//'::a'//nl//'print *,storage_size(a)'//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'lowerbound fixture')
  e=p%code(1)%items(1);a=p%expressions(e)%args(1)
  deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
  call evaluate_constant(p,e,v,d);call expect(d%code/=0,'args lowerbound runtime')
  d=diagnostic_t();call verify_frontend(source,p,d);call expect(d%code/=0,'args lowerbound adapter')
 end do
 ! KIND selectors retain strict immutable parameter cache identity.
 do m=1,3
  source='program p'//nl//'integer,parameter::k=8'//nl//'print *,storage_size(1,kind=k)'//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'selector fixture')
  e=p%code(1)%items(1);a=p%expressions(e)%args(2);k=p%expressions(a)%symbol
  if(m==1)p%symbols(k)%constant_value%i=4
  if(m==2)p%expressions(p%symbols(k)%initializer_expr)%value%i=4
  if(m==3)p%symbols(k)%initializer_expr=a
  call evaluate_constant(p,e,v,d);call expect(d%code/=0,'selector cache rejection')
 end do
 ! Source identity is not merely equal type, kind and value.
 source='program p'//nl//'print *,storage_size(a=4,kind=4)'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'keyword fixture')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 p%expressions(e)%args(1)=p%expressions(e)%args(2);p%expressions(e)%args(2)=a
 call verify_frontend(source,p,d);call expect(d%code/=0,'keyword source identity')
 source='program p'//nl//'print *,storage_size(a=(2+2),kind=(2+2))'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'composite keyword fixture')
 call verify_frontend(source,p,d);call expect(d%code==0,'parenthesized keyword control')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 p%expressions(e)%args(1)=p%expressions(e)%args(2);p%expressions(e)%args(2)=a
 call verify_frontend(source,p,d);call expect(d%code/=0,'composite source identity')
 ! Literal payloads are checked even though the inquiry does not need values.
 do t=1,4
  select case(t)
  case(1);expr='1'
  case(2);expr='1d0'
  case(3);expr='.true.'
  case(4);expr="'abc'"
  end select
  source='program p'//nl//'print *,storage_size('//expr//')'//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'literal fixture')
  e=p%code(1)%items(1);a=p%expressions(e)%args(1)
  p%expressions(a)%value%tag=ty_derived_base+1
  call evaluate_constant(p,e,v,d);call expect(d%code/=0,'literal payload rejection')
 end do
 ! Shared-DAG and depth limits reject before expensive recursive evaluation.
 call parse_subset('program p'//nl//'print *,storage_size(1d0)'//nl//'end program',p,d)
 call expect(d%code==0,'DAG fixture');e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 do j=1,17
  k=p%ne+1;p%ne=k
  p%expressions(k)=expr_t(kind=ex_binary,op='+',typ=ty_real,real_kind=8,left=a,right=a)
  a=k
 end do
 k=p%ne+1;p%ne=k;p%expressions(k)=p%expressions(e);p%expressions(k)%args=[a]
 call expect(.not.valid_storage_size(p,k),'expanded DAG budget')
 call parse_subset('program p'//nl//'print *,storage_size(1d0)'//nl//'end program',p,d)
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 do j=1,513
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_unary,op='+',typ=ty_real,real_kind=8,left=a);a=k
 end do
 k=p%ne+1;p%ne=k;p%expressions(k)=p%expressions(e);p%expressions(k)%args=[a]
 call expect(.not.valid_storage_size(p,k),'depth budget')
 print *,'PASS STORAGE_SIZE native assertions:',checks
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,t,f,m,label
 if(allocated(d%message))print *,d%message
 error stop 'STORAGE_SIZE invariant failure'
 end subroutine
end program
