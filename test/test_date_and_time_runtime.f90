! SPDX-License-Identifier: MIT
program test_date_and_time_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p,q,healthy
 type(diagnostic_t)::d
 integer::checks=0,j,k,pc,e,s,ve,vs
 source='program p'//nl//'character(12)::da,ti,zo'//nl//'integer(8)::v(-2:7)'//nl// &
  'call date_and_time(da,ti,zo,v)'//nl// &
  'if(da(9:)/="    ".or.ti(11:)/="  ".or.zo(6:)/="       ")error stop 1'//nl// &
  'if(v(-1)/=-huge(0_8))then'//nl//'if(v(-1)<1.or.v(-1)>12)error stop 2'//nl//'end if'//nl// &
  'if(v(4)/=-huge(0_8))then'//nl//'if(v(4)<0.or.v(4)>60)error stop 3'//nl//'end if'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'live calendar padded outputs and INTEGER8 lower bounds')
 healthy=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_date_and_time)pc=j
 enddo
 call check(pc>0,'DATE_AND_TIME opcode exists')
 e=p%code(pc)%items(1);s=p%expressions(e)%symbol;ve=p%code(pc)%items(4);vs=p%expressions(ve)%symbol
 call check(valid_date_and_time(p,p%code(pc)),'public calendar validator baseline')
 do k=1,70
  q=p
  select case(k)
  case(1);q%code(pc)%a=1
  case(2);q%code(pc)%b=1
  case(3);q%code(pc)%c=1
  case(4);q%code(pc)%d=1
  case(5);q%code(pc)%symbol=s
  case(6);q%code(pc)%target=1
  case(7);q%code(pc)%third=1
  case(8);q%code(pc)%component=1
  case(9);q%code(pc)%generic_id=1
  case(10);q%code(pc)%bound_type=1
  case(11);q%code(pc)%bound_binding=1
  case(12);q%code(pc)%construct_name='bad'
  case(13);q%code(pc)%format='*'
  case(14);q%code(pc)%format_expr=1
  case(15);q%code(pc)%advance_expr=1
  case(16);q%code(pc)%advance_mode=1
  case(17);q%code(pc)%err_expr=1
  case(18);q%code(pc)%err_target=1
  case(19);q%code(pc)%statement_label=90
  case(20);deallocate(q%code(pc)%items)
  case(21);q%code(pc)%items=[e]
  case(22);q%code(pc)%items(2)=e
  case(23);q%code(pc)%items(1)=q%ne+1
  case(24);q%expressions(e)%kind=ex_literal
  case(25);q%expressions(e)%symbol=0
  case(26);q%expressions(e)%scope=1
  case(27);q%expressions(e)%lexical_block=1
  case(28);q%expressions(e)%parenthesized=.true.
  case(29);q%expressions(e)%typ=ty_integer
  case(30);q%expressions(e)%real_kind=8
  case(31);q%expressions(e)%rank=1
  case(32);q%expressions(e)%extent=1
  case(33);q%expressions(e)%dims(1)=1
  case(34);q%expressions(e)%character_len=-1
  case(35);q%expressions(e)%left=1
  case(36);q%expressions(e)%right=1
  case(37);q%expressions(e)%left2=1
  case(38);q%expressions(e)%stride2=1
  case(39);q%expressions(e)%left3=1
  case(40);q%expressions(e)%args=[integer::]
  case(41);q%expressions(e)%constructor_kind_expr=1
  case(42);q%expressions(e)%constructor_owner=1
  case(43);q%expressions(e)%value%i=1
  case(44);q%symbols(s)%is_parameter=.true.
  case(45);q%symbols(s)%is_allocatable=.true.
  case(46);q%symbols(s)%is_pointer=.true.
  case(47);q%symbols(s)%dummy_intent=1
  case(48);q%symbols(s)%deferred_character=.true.
  case(49);q%symbols(s)%character_len=65537
  case(50);q%symbols(vs)%rank=2
  case(51);q%symbols(vs)%real_kind=2
  case(52);q%symbols(vs)%upper_bound=3
  case(53);q%expressions(ve)%extent=7
  case(54);q%expressions(ve)%dims(1)=10
  case(55);q%symbols(vs)%lower_bound=-huge(0_int64)
  case(56);q%symbols(vs)%upper_bound=huge(0_int64)
  case(57);q%symbols(vs)%is_automatic=.true.
  case(58);q%symbols(vs)%assumed_shape=.true.
  case(59);q%symbols(vs)%upper_expr=1
  case(60);q%symbols(vs)%upper_bound2=2
  case(61);q%symbols(vs)%is_optional=.true.
  case(62)
   deallocate(q%code(pc)%items);allocate(q%code(pc)%items(0:3));q%code(pc)%items=0
  case(63);q%expressions(ve)%value%record=record_value_t()
  case(64);q%symbols(s)%character_len=13;q%expressions(e)%character_len=13
  case(65);q%symbols(vs)%upper_bound=8;q%expressions(ve)%extent=11
  case(66);q%expressions(q%symbols(s)%length_expr)%scope=1
  case(67);q%expressions(q%symbols(vs)%upper_expr)%scope=1
  case(68);q%expressions(q%symbols(s)%length_expr)%kind=ex_user_call
  case(69);q%symbols(s)%length_expr=e
  case(70);q%symbols(vs)%lower_expr=ve
  end select
  call check(.not.valid_date_and_time(q,q%code(pc)),'public guard rejects calendar mutation')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects calendar mutation')
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects calendar mutation')
 enddo
 d=diagnostic_t();call execute_program(healthy,d,max_steps=25_int64)
 call check(d%code/=0,'calendar fixed precharge rejects exhausted budget')
 call compile('program p'//nl//'character(0)::d'//nl//'character(2)::t'//nl//'character(1)::z'//nl// &
  'call date_and_time(zone=z,date=d,time=t)'//nl//'call date_and_time()'//nl//'call date_and_time'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'short zero length keyword omissions and empty calls')
 call compile('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(d,t,z,v)'//nl// &
  'character(8),optional,intent(out)::d'//nl//'character(10),optional,intent(out)::t'//nl//'character(5),optional,intent(out)::z'//nl// &
  'integer,optional,intent(out)::v(:)'//nl//'call date_and_time(d,t,z,v)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'absent optional outputs are omitted')
 call compile('program p'//nl//'integer::v(10),x'//nl//'v=42'//nl//'call date_and_time(values=v)'//nl// &
  'x=v(9)'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'VALUES trailing elements become undefined on success')
 call compile('program p'//nl//'if(f()/=1)error stop 1'//nl//'contains'//nl//'integer function f()'//nl// &
  'character(8)::d'//nl//'call date_and_time(date=d)'//nl//'f=1'//nl//'end function'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'ordinary function may query calendar')
 q=p
 do j=1,q%np
  q%procedures(j)%is_pure=.true.
 enddo
 d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'forged PURE calendar call rejected')
 call compile('program p'//nl//'integer::v(1000000:1000007),w(-1000007:-1000000)'//nl// &
  'call date_and_time(values=v)'//nl//'call date_and_time(values=w)'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'large positive and negative coordinate small extents')
 call compile('program p'//nl//'integer::v(8)'//nl//'call f(v)'//nl//'contains'//nl// &
  'subroutine f(v)'//nl//'integer,optional,intent(out)::v(:)'//nl//'call date_and_time(values=v)'//nl// &
  'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'present assumed-shape optional VALUES')
 call compile('program p'//nl//'integer::v(7)'//nl//'call f(v)'//nl//'contains'//nl// &
  'subroutine f(v)'//nl//'integer,optional,intent(out)::v(:)'//nl//'call date_and_time(values=v)'//nl// &
  'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'short present assumed-shape VALUES rejected')
 call compile('program p'//nl//'integer::v(12)'//nl//'v=42'//nl//'call f(v(11:2:-1))'//nl// &
  'if(v(1)/=42.or.v(12)/=42)error stop 1'//nl//'if(v(11)<1900)error stop 2'//nl// &
  'contains'//nl//'subroutine f(v)'//nl//'integer,optional,intent(out)::v(:)'//nl// &
  'call date_and_time(values=v)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'forwarded reversed section preserves unrelated parent cells')
 call compile('program p'//nl//'character(10)::d'//nl//'call f(d,d)'//nl//'contains'//nl// &
  'subroutine f(a,b)'//nl//'character(10),intent(out)::a,b'//nl//'call date_and_time(date=a,time=b)'//nl// &
  'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'aliased character actual outputs rejected before sample')
 call compile('module m'//nl//'character(8)::d'//nl//'integer::v(8)'//nl//'end module'//nl// &
  'program p'//nl//'use m,only:d,v'//nl//'call date_and_time(date=d,values=v)'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'imported module outputs retain declaration owner cache provenance')
 call compile('program p'//nl//'integer::v(12),x'//nl//'v=42'//nl//'call f(v(11:2:-1))'//nl// &
  'x=v(2)'//nl//'contains'//nl//'subroutine f(v)'//nl//'integer,optional,intent(out)::v(:)'//nl// &
  'call date_and_time(values=v)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'forwarded VALUES undefined tail flags scatter back')
 source='program p'//nl//'integer,parameter::n=4+4'//nl//'character(n)::da'//nl//'integer::v(n)'//nl// &
  'call date_and_time(date=da,values=v)'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'computed parameter declaration caches')
 do j=1,p%nc
  if(p%code(j)%op==op_date_and_time)pc=j
 enddo
 s=0
 do j=1,p%ns
  if(p%symbols(j)%name=='n')s=j
 enddo
 do k=1,4
  q=p
  select case(k)
  case(1);q%symbols(s)%constant_value%i=9
  case(2);q%symbols(s)%is_parameter=.false.
  case(3);q%symbols(s)%initializer_expr=q%ne
  case(4);q%expressions(q%symbols(s)%initializer_expr)%scope=1
  end select
  call check(.not.valid_date_and_time(q,q%code(pc)),'declaration parameter proof rejects bad cache/dependency')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'source rejects declaration parameter mutation')
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects declaration parameter mutation')
 enddo
 d=diagnostic_t();call execute_program(healthy,d);call check(d%code==0,'healthy calendar retry')
 print *, 'PASS: DATE_AND_TIME runtime checks:',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'calendar fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'calendar fixture binds')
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
