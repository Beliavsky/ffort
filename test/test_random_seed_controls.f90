! SPDX-License-Identifier: MIT
program test_random_seed_controls
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,validate_scalar_session_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,body
 type(program_t)::p,q,healthy
 type(diagnostic_t)::d
 integer(int64),target::state
 integer::checks=0,j,k,pc,e,s,putpc,pute,param,init,mutable
 source='program p'//nl//'integer::n,g(2),a(1)'//nl//'a=[7]'//nl// &
  'call random_seed(size=n)'//nl//'if(n/=1)error stop 1'//nl// &
  'call random_seed(get=g)'//nl//'call random_seed(put=a+1)'//nl//'end program'
 call compile(source);state=12345;call execute_program(p,d,random_state=state)
 call check(d%code==0.and.state==8,'SIZE GET PUT arithmetic baseline')
 healthy=p;pc=0;putpc=0
 do j=1,p%nc
  if(p%code(j)%op/=op_random_seed)cycle
  if(p%code(j)%items(3)/=0)pc=j
  if(p%code(j)%items(2)/=0)putpc=j
 enddo
 call check(pc>0.and.putpc>0,'control opcodes found')
 e=p%code(pc)%items(3);s=p%expressions(e)%symbol;pute=p%code(putpc)%items(2)
 do k=1,43
  q=p
  select case(k)
  case(1);q%code(pc)%a=1
  case(2);q%code(pc)%b=1
  case(3);q%code(pc)%c=1
  case(4);q%code(pc)%d=1
  case(5);q%code(pc)%symbol=s
  case(6);q%code(pc)%target=1
  case(7);q%code(pc)%items=[e]
  case(8);q%code(pc)%items=0
  case(9);q%code(pc)%items(1)=q%ne+1
  case(10);q%code(pc)%items(1)=e
  case(11);q%code(pc)%format='*'
  case(12);q%code(pc)%advance_expr=1
  case(13);q%code(pc)%err_expr=1
  case(14);q%code(pc)%statement_label=90
  case(15);q%expressions(e)%kind=ex_literal
  case(16);q%expressions(e)%rank=2
  case(17);q%expressions(e)%real_kind=8
  case(18);q%expressions(e)%scope=1
  case(19);q%expressions(e)%lexical_block=1
  case(20);q%expressions(e)%parenthesized=.true.
  case(21);q%expressions(e)%left=1
  case(22);q%expressions(e)%dims(1)=2
  case(23);q%expressions(e)%extent=3
  case(24);q%expressions(e)%value%i=1
  case(25);q%symbols(s)%is_parameter=.true.
  case(26);q%symbols(s)%is_pointer=.true.
  case(27);q%symbols(s)%dummy_intent=1
  case(28);q%symbols(s)%upper_bound=3
  case(29);q%expressions(pute)%kind=ex_user_call
  case(30);q%expressions(pute)%left=pute
  case(31);q%expressions(pute)%left=q%ne+1
  case(32);q%expressions(pute)%rank=0
  case(33);q%expressions(pute)%real_kind=8
  case(34);q%expressions(pute)%generic_id=1
  case(35);q%expressions(pute)%bound_type=1
  case(36);q%expressions(pute)%third=1
  case(37);q%expressions(pute)%value%i=1
  case(38);q%expressions(pute)%scope=1
  case(39);q%expressions(pute)%constructor_owner=1
  case(40);q%expressions(pute)%op='random_number'
  case(41);q%expressions(pute)%args=[1]
  case(42);q%expressions(pute)%symbol=s
  case(43)
   deallocate(q%code(pc)%items);allocate(q%code(pc)%items(0:2));q%code(pc)%items=[0,0,e]
  end select
  j=pc;if(k>=29.and.k<=42)j=putpc
  call check(.not.valid_random_seed(q,q%code(j)),'public guard rejects seed mutation')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects seed mutation')
  state=12345;d=diagnostic_t();call execute_program(q,d,random_state=state)
  call check(d%code/=0.and.state==12345,'bad descriptor preserves stream')
 enddo
 call compile('program p'//nl//'integer::n'//nl//'integer,allocatable::g(:)'//nl//'real::x(3),y(3)'//nl// &
  'call random_seed(size=n)'//nl//'allocate(g(n))'//nl//'call random_seed(get=g)'//nl// &
  'call random_number(x)'//nl//'call random_seed(put=g)'//nl//'call random_number(y)'//nl// &
  'if(any(x/=y))error stop 1'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0,'allocated GET snapshot PUT exact replay')
 do k=1,3
  select case(k)
  case(1);body='call random_seed(put=[0])'
  case(2);body='call random_seed(put=[-5])'
  case(3);body='call random_seed(put=[-huge(0)-1])'
  end select
  call compile('program p'//nl//body//nl//'end program')
  state=12345;call execute_program(p,d,random_state=state);call check(d%code==0,'zero and negative PUT allowed')
  select case(k)
  case(1);call check(state==2147483646_int64,'zero PUT map')
  case(2);call check(state==2147483641_int64,'negative PUT map')
  case(3);call check(state==2147483644_int64,'minimum default integer PUT map')
  end select
 enddo
 call compile('program p'//nl//'integer::n,g(1)'//nl//'call random_seed(size=n)'//nl// &
  'call random_seed(get=g)'//nl//'if(g(1)/=12345)error stop 1'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0.and.state==12345,'SIZE and GET do not advance stream')
 call compile('program p'//nl//'integer::a(1)'//nl//'call random_seed(put=a)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code/=0.and.state==12345,'undefined PUT leaves stream unchanged')
 call compile('program p'//nl//'integer::z'//nl//'z=0'//nl//'call random_seed(put=[1/z])'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code/=0.and.state==12345,'failed PUT evaluation leaves stream unchanged')
 call compile('program p'//nl//'call random_seed(put=[7])'//nl//'end program')
 state=12345;call execute_program(p,d,max_steps=20_int64,random_state=state)
 call check(d%code/=0.and.state==12345,'PUT budget failure leaves stream unchanged')
 call compile('program p'//nl//'integer,allocatable::a(:)'//nl//'call random_seed(put=a)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0.and.state==104729,'whole unallocated PUT is absent and resets')
 call compile('program p'//nl//'integer,allocatable::a(:)'//nl//'call random_seed(get=a)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0.and.state==104729,'whole unallocated GET is absent and resets')
 call compile('program p'//nl//'integer,allocatable::a(:)'//nl//'call random_seed(put=a+1)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code/=0.and.state==12345,'unallocated expression remains present and fails')
 call compile('program p'//nl//'integer::g(2),x'//nl//'g=42'//nl//'call random_seed(get=g)'//nl//'x=g(2)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code/=0.and.state==12345,'GET larger tail is undefined')
 source='module m'//nl//'contains'//nl//'subroutine f(n,p,g)'//nl// &
  'integer,optional,intent(out)::n,g(:)'//nl//'integer,optional,intent(in)::p(:)'//nl// &
  'call random_seed(size=n,put=p,get=g)'//nl//'end subroutine'//nl//'end module'//nl
 call compile(source//'program main'//nl//'use m'//nl//'integer::g(4)'//nl//'g=42'//nl// &
  'call f(g=g(3:2:-1))'//nl//'if(g(1)/=42.or.g(4)/=42.or.g(3)/=12345)error stop 1'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0.and.state==12345,'optional GET reverse section copyback preserves endpoints')
 call compile(source//'program main'//nl//'use m'//nl//'integer::n,g(1)'//nl//'call f(n=n,g=g)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code/=0.and.state==12345,'multiple effectively present arguments rejected atomically')
 call compile(source//'program main'//nl//'use m'//nl//'call f()'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state);call check(d%code==0.and.state==104729,'all absent forwarded controls reset')
 call compile('program p'//nl//'integer::a(2)'//nl//'a(1)=7'//nl// &
  'call random_seed(put=a)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state)
 call check(d%code==0.and.state==7,'bare PUT ignores undefined unused tail')
 call compile('program p'//nl//'integer::g(3)'//nl//'real::x(3),y(3)'//nl// &
  'call random_seed(get=g)'//nl//'call random_number(x)'//nl//'call random_seed(put=g)'//nl// &
  'call random_number(y)'//nl//'if(any(x/=y))error stop 1'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state)
 call check(d%code==0,'oversized GET snapshot bare PUT exactly replays')
 call compile('program p'//nl//'integer::g(3)'//nl//'call random_seed(get=g)'//nl// &
  'call random_seed(put=g+0)'//nl//'end program')
 state=12345;call execute_program(p,d,random_state=state)
 call check(d%code/=0.and.state==12345,'computed PUT validates undefined tail and preserves stream')
 source='program p'//nl//'integer,parameter::seed(1)=[123]'//nl//'integer::n'//nl// &
  'call random_seed(size=n)'//nl//'call random_seed(put=seed)'//nl//'end program'
 call compile(source);state=12345;call execute_program(p,d,random_state=state)
 call check(d%code==0.and.state==123,'parameter array PUT baseline')
 do j=1,p%nc
  if(p%code(j)%op/=op_random_seed)cycle
  if(p%code(j)%items(1)/=0)mutable=p%code(j)%items(1)
  if(p%code(j)%items(2)/=0)putpc=j
 enddo
 e=p%code(putpc)%items(2);param=p%expressions(e)%symbol;init=p%symbols(param)%initializer_expr
 do k=1,8
  q=p
  select case(k)
  case(1);q%symbols(param)%constant_values(1)%i=124
  case(2);q%symbols(param)%constant_values=[value_t(tag=ty_integer,i=123_int64),value_t(tag=ty_integer,i=0_int64)]
  case(3);deallocate(q%symbols(param)%constant_values)
  case(4);q%expressions(init)%scope=1
  case(5);q%symbols(param)%scope=1
  case(6);q%expressions(init)%kind=ex_user_call
  case(7);q%expressions(init)%args(1)=mutable
  case(8);q%symbols(param)%initializer_expr=e
  end select
  if(k>=4)call check(.not.valid_random_seed(q,q%code(putpc)),'parameter declaration dependency guard')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'source rejects parameter cache/provenance mutation')
  d=diagnostic_t();state=12345;call execute_program(q,d,random_state=state)
  call check(d%code/=0.and.state==12345,'parameter cache/provenance error preserves stream')
 enddo
 source='program p'//nl//'integer,parameter::seed(2)=1'//nl//'call random_seed(put=seed)'//nl//'end program'
 call compile(source);state=12345;call execute_program(p,d,random_state=state)
 call check(d%code==0.and.state==1,'scalar-expanded parameter array PUT')
 do j=1,p%nc
  if(p%code(j)%op==op_random_seed)putpc=j
 enddo
 param=p%expressions(p%code(putpc)%items(2))%symbol
 do k=1,3
  q=p
  select case(k)
  case(1);q%symbols(param)%constant_values(2)%i=2
  case(2);q%symbols(param)%upper_bound=3
  case(3);q%symbols(param)%upper_bound=huge(0_int64)
  end select
  d=diagnostic_t();state=12345;call execute_program(q,d,random_state=state)
  call check(d%code/=0.and.state==12345,'scalar expansion bad cache/shape rejected atomically')
 enddo
 d=diagnostic_t();call parse_subset('program p'//nl//'call random_seed()'//nl//'end program',p,d)
 call check(d%code==0,'legacy noarg parses');call validate_scalar_session_program(p,d)
 call check(d%code==0,'legacy noarg persistent canonical admission unchanged')
 print *, 'PASS: RANDOM_SEED controls checks:',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'seed fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'seed fixture binds')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *, 'FAIL: ',label,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
