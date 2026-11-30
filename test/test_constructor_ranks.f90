program test_constructor_ranks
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
 character(30),parameter::decls(6)=[character(30)::'integer','integer(8)','real','real(8)','logical','character(2)']
 character(10),parameter::vals(6)=[character(10)::'1','1_8','1.0','1d0','.true.',"'AB'"]
 character(:),allocatable::source,decl,expr
 integer::t,r,f,m,e,a,k,j,checks
 checks=0
 do t=1,6
 do r=2,3
 do f=1,3
 do m=0,18
  decl=trim(decls(t))//'::a('
  if(f==3)then
   decl=decl//'0,2'
  else
   decl=decl//'2,2'
  end if
  if(r==3)decl=decl//',1'
  decl=decl//')'
  expr='[a]';if(f==2)expr='kind([a])'
  source='program p'//nl//'implicit none'//nl//decl//nl//'a='//trim(vals(t))//nl//'print *,'//expr//nl//'end program'
  call parse_subset(source,p,d);call expect(d%code==0,'parse')
  e=0
  do j=1,p%ne
   if(p%expressions(j)%kind==ex_constructor)e=j
  end do
  call expect(e>0,'find constructor');a=p%expressions(e)%args(1)
  select case(m)
  case(1);p%expressions(e)%rank=2
  case(2);p%expressions(e)%extent=99
  case(3);p%expressions(e)%dims=1
  case(4);p%expressions(a)%rank=4
  case(5);p%expressions(a)%extent=99
  case(6);p%expressions(a)%dims(1)=99
  case(7);p%symbols(p%expressions(a)%symbol)%upper_bound=99
  case(8);p%expressions(a)%typ=ty_derived_base+1
  case(9);p%expressions(a)%real_kind=16
  case(10);p%expressions(e)%args(1)=e
  case(11);p%expressions(e)%args(1)=0
  case(12);p%expressions(e)%args(1)=p%ne+1
  case(13);deallocate(p%expressions(e)%args)
  case(14)
   deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
  case(15);p%expressions(a)%dims=huge(1_int64)
  case(16);p%expressions(a)%character_len=99
  case(17);p%expressions(e)%extent=-2
  case(18);p%expressions(a)%dims(3)=99
  end select
  call verify_frontend(source,p,d);call expect((d%code==0).eqv.(m==0),'adapter')
  d=diagnostic_t();call execute_program(p,d);call expect((d%code==0).eqv.(m==0),'runtime')
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
  d=diagnostic_t();call evaluate_constant(p,k,v,d);call expect((d%code==0).eqv.(m==0),'KIND')
 end do
 end do
 end do
 end do
 ! Shared variable DAGs use one aggregate validation budget.
 source='program p'//nl//'integer::a(2,2)'//nl//'print *,[a]'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'shared variable fixture')
 e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 do j=1,2
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_binary,op='+',typ=ty_integer,rank=2, &
   extent=4_int64,dims=[2_int64,2_int64,1_int64],left=a,right=a);a=k
 end do
 k=p%ne+1;p%ne=k;p%expressions(k)=p%expressions(e);p%expressions(k)%args=[a]
 call expect(valid_constructor_rank_items(p,k),'small shared variable DAG')
 do j=1,16
  k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_binary,op='+',typ=ty_integer,rank=2, &
   extent=4_int64,dims=[2_int64,2_int64,1_int64],left=a,right=a);a=k
 end do
 k=p%ne+1;p%ne=k;p%expressions(k)=p%expressions(e);p%expressions(k)%args=[a]
 call expect(.not.valid_constructor_rank_items(p,k),'aggregate shared variable budget')
 ! Reservation cleanup is local to each failed execution; retry valid nested data.
 source='program p'//nl//'integer::a(2,2),i'//nl//'a=2'//nl// &
  'print *,[(a/(2-i),i=1,2)]'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'failure fixture')
 call execute_program(p,d);call expect(d%code/=0,'data error')
 source='program p'//nl//'integer::a(2,2),i,j'//nl//'a=2'//nl// &
  'if(sum([((a,i=1,2),j=1,2)])/=32)error stop 1'//nl// &
  'if(size([(a,i=1,0)])/=0)error stop 2'//nl// &
  'if(sum([(a,i=1,2)])/=16)error stop 3'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'nested retry fixture')
 do j=1,3
  d=diagnostic_t();call execute_program(p,d);call expect(d%code==0,'nested repeated execution')
 end do
 ! Buffer values coexist with a materialized rank-two CSHIFT child.
 source='program p'//nl//'integer::a(2,250000),i'//nl//'a=1'//nl// &
  'print *,size([(a,cshift(a,0),i=1,1)])'//nl//'end program'
 call parse_subset(source,p,d);call expect(d%code==0,'live budget fixture')
 call execute_program(p,d,max_steps=100000000_int64);call expect(d%code/=0,'combined staged and child cap')
 call expect(index(d%message,'constructor element limit exceeded')>0,'budget diagnostic')
 print *,'PASS constructor rank native assertions:',checks
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,t,r,f,m,label
 if(allocated(d%message))print *,d%message
 error stop 'constructor rank invariant failure'
 end subroutine
end program
