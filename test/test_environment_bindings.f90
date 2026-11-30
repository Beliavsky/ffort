! SPDX-License-Identifier: MIT
program test_environment_bindings
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:environment_binding_t,validate_environment_bindings,execute_program,validate_scalar_session_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(environment_binding_t)::env(5),badenv(5)
 type(environment_binding_t),allocatable::large(:)
 type(program_t)::p,q,healthy,effects
 type(diagnostic_t)::d
 integer::checks=0,k,j,pc,e,s,name,trimroot,param
 integer(int64),target::state
 env(1)%name='HOME';env(1)%value='/safe/home'
 env(2)%name='EMPTY';env(2)%value=''
 env(3)%name='KEY ';env(3)%value='spaced'
 env(4)%name='KEY';env(4)%value='plain'
 env(5)%name='home';env(5)%value='lower'
 call validate_environment_bindings(env,d);call check(d%code==0,'explicit binding map valid including space-distinct names')
 source='program p'//nl//'character(4)::v'//nl//'integer::n,st'//nl// &
  'call get_environment_variable("HO"//trim("ME "),v,n,st,.true.)'//nl// &
  'if(v/="/saf".or.n/=10.or.st/=-1)error stop 1'//nl//'end program'
 call compile(source);call execute_program(p,d,environment=env)
 call check(d%code==0,'expression NAME truncation status and full length')
 healthy=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_environment_query)pc=j
 enddo
 call check(pc>0,'environment opcode exists')
 e=p%code(pc)%items(2);s=p%expressions(e)%symbol;name=p%code(pc)%items(1);trimroot=p%code(pc)%items(5)
 do k=1,38
  q=p
  select case(k)
  case(1);q%code(pc)%a=1
  case(2);q%code(pc)%d=1
  case(3);q%code(pc)%target=1
  case(4);q%code(pc)%symbol=s
  case(5);q%code(pc)%format='*'
  case(6);q%code(pc)%items=[name]
  case(7);q%code(pc)%items(1)=0
  case(8);q%code(pc)%items(1)=q%ne+1
  case(9);q%code(pc)%items(4)=q%code(pc)%items(3)
  case(10);q%code(pc)%err_expr=1
  case(11);q%code(pc)%statement_label=1
  case(12);q%code(pc)%advance_expr=1
  case(13);q%expressions(e)%kind=ex_literal
  case(14);q%expressions(e)%parenthesized=.true.
  case(15);q%expressions(e)%rank=1
  case(16);q%expressions(e)%real_kind=8
  case(17);q%expressions(e)%scope=1
  case(18);q%expressions(e)%lexical_block=1
  case(19);q%expressions(e)%extent=1
  case(20);q%expressions(e)%value%i=1
  case(21);q%symbols(s)%is_parameter=.true.
  case(22);q%symbols(s)%is_allocatable=.true.
  case(23);q%symbols(s)%is_pointer=.true.
  case(24);q%symbols(s)%dummy_intent=1
  case(25);q%symbols(s)%character_len=5;q%expressions(e)%character_len=5
  case(26);q%expressions(name)%kind=ex_user_call
  case(27);q%expressions(name)%left=name
  case(28);q%expressions(name)%generic_id=1
  case(29);q%expressions(name)%scope=1
  case(30);q%expressions(name)%rank=1
  case(31);q%expressions(name)%typ=ty_integer
  case(32);q%expressions(name)%value%s='forged'
  case(33);q%expressions(trimroot)%typ=ty_integer
  case(34);q%expressions(trimroot)%real_kind=8
  case(35);q%expressions(trimroot)%rank=1
  case(36);q%expressions(trimroot)%kind=ex_user_call
  case(37);q%expressions(trimroot)%lexical_block=1
  case(38)
   deallocate(q%code(pc)%items);allocate(q%code(pc)%items(0:4));q%code(pc)%items=[name,e,0,0,0]
  end select
  call check(.not.valid_environment_query(q,q%code(pc)),'public environment schema rejects mutation')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects environment mutation')
  d=diagnostic_t();call execute_program(q,d,environment=env);call check(d%code/=0,'runtime rejects environment mutation')
 enddo
 d=diagnostic_t();call parse_subset('program p'//nl//'call random_seed()'//nl//'end program',effects,d)
 call check(d%code==0,'observable effect fixture parses')
 do k=1,8
  badenv=env
  select case(k)
  case(1);badenv(2)%name='HOME'
  case(2);badenv(2)%name=''
  case(3);badenv(2)%name='BAD=NAME'
  case(4);badenv(2)%name='BAD'//achar(0)
  case(5);badenv(2)%value='BAD'//achar(0)
  case(6);badenv(2)%name=repeat('n',4097)
  case(7);badenv(2)%value=repeat('v',65537)
  case(8);deallocate(badenv(2)%value)
  end select
  d=diagnostic_t();call validate_environment_bindings(badenv,d);call check(d%code/=0,'invalid explicit binding rejected')
  d=diagnostic_t();state=777;call execute_program(effects,d,environment=badenv,random_state=state)
  call check(d%code/=0.and.state==777,'invalid map rejected before execution')
 enddo
 allocate(large(65));d=diagnostic_t();call validate_environment_bindings(large,d)
 call check(d%code/=0,'binding count bounded');deallocate(large);allocate(large(17))
 do j=1,17
  large(j)%name=achar(64+j);large(j)%value=repeat('v',65536)
 enddo
 d=diagnostic_t();call validate_environment_bindings(large,d);call check(d%code/=0,'binding total bytes bounded')
 call compile('program p'//nl//'character(16)::v'//nl//'integer::n,st'//nl// &
  'call get_environment_variable("PATH",v,n,st)'//nl//'if(v/=" ".or.n/=0.or.st/=1)error stop 1'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'omitted map is empty and never reads host PATH')
 call compile('program p'//nl//'character(16)::v'//nl//'integer::st'//nl// &
  'call get_environment_variable("KEY ",v,status=st,trim_name=.false.)'//nl// &
  'if(trim(v)/="spaced".or.st/=0)error stop 1'//nl// &
  'call get_environment_variable("KEY ",v,status=st)'//nl//'if(trim(v)/="plain".or.st/=0)error stop 2'//nl// &
  'call get_environment_variable("home",v,status=st)'//nl//'if(trim(v)/="lower")error stop 3'//nl//'end program')
 call execute_program(p,d,environment=env);call check(d%code==0,'case and requested trailing-space identity')
 call compile('program p'//nl//'character(16)::v'//nl//'v="HOME"'//nl// &
  'call get_environment_variable(v,v)'//nl//'if(trim(v)/="/safe/home")error stop 1'//nl//'end program')
 call execute_program(p,d,environment=env);call check(d%code==0,'NAME is snapshotted before aliased VALUE output')
 call compile('program p'//nl//'character(0)::v'//nl//'integer::n,st'//nl// &
  'call get_environment_variable("EMPTY",v,n,st)'//nl//'if(n/=0.or.st/=0)error stop 1'//nl// &
  'call get_environment_variable("HOME",v,n,st)'//nl//'if(n/=10.or.st/=-1)error stop 2'//nl//'end program')
 call execute_program(p,d,environment=env);call check(d%code==0,'empty value and zero-length destination')
 source='module m'//nl//'contains'//nl//'subroutine f(v,n,st,tr)'//nl// &
  'character(4),optional,intent(out)::v'//nl//'integer,optional,intent(out)::n,st'//nl// &
  'logical,optional,intent(in)::tr'//nl//'call get_environment_variable("HOME ",v,n,st,tr)'//nl// &
  'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::n,st'//nl// &
  'call f()'//nl//'call f(n=n,st=st)'//nl//'if(n/=10.or.st/=0)error stop 1'//nl//'end program'
 call compile(source);call execute_program(p,d,environment=env)
 call check(d%code==0,'nested context and absent optional output/TRIM_NAME defaults')
 d=diagnostic_t();call execute_program(healthy,d,environment=env,max_steps=20_int64)
 call check(d%code/=0,'environment query budget failure before commit')
 source='program p'//nl//'character(*),parameter::key="HOME"'//nl//'character(16)::v'//nl// &
  'call get_environment_variable(key,v)'//nl//'end program'
 call compile(source);call execute_program(p,d,environment=env);call check(d%code==0,'parameter NAME cache baseline')
 param=0
 do j=1,p%ns
  if(p%symbols(j)%name=='key')param=j
 enddo
 q=p;q%symbols(param)%constant_value%s='home'
 d=diagnostic_t();call execute_program(q,d,environment=env)
 call check(d%code/=0,'corrupted parameter NAME cache cannot select another binding')
 d=diagnostic_t();call validate_scalar_session_program(p,d);call check(d%code/=0,'environment opcode remains outside persistent REPL')
 badenv=env;badenv(1)%value='changed'
 call compile('program p'//nl//'character(16)::v'//nl//'call get_environment_variable("HOME",v)'//nl// &
  'if(trim(v)/="changed")error stop 1'//nl//'end program')
 call execute_program(p,d,environment=badenv);call check(d%code==0,'edited caller map is revalidated on a new execution')
 badenv(2)%name='HOME';d=diagnostic_t();state=777
 call execute_program(effects,d,environment=badenv,random_state=state)
 call check(d%code/=0.and.state==777,'reused map edited into duplicates rejected before effects')
 deallocate(large);allocate(large(0:0));large(0)%name='HOME';large(0)%value='changed'
 d=diagnostic_t();call execute_program(p,d,environment=large)
 call check(d%code==0,'explicit input lower bounds normalized into internal binding storage')
 call compile('program p'//nl//'integer::st'//nl//'call get_environment_variable("HOME",status=st)'//nl// &
  'if(st/=1)error stop 1'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'prior explicit map does not leak into later omitted environment')
 d=diagnostic_t();call execute_program(healthy,d,environment=env);call check(d%code==0,'healthy retry after invalid inputs')
 print *, 'PASS: environment binding checks:',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'environment fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'environment fixture binds')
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
