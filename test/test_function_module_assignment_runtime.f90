! SPDX-License-Identifier: MIT
program test_function_module_assignment_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_limits,only:max_only_names
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(value_t)::value,noargs(0)
 integer::checks=0,k,j,pc,s,f,rhs,idx,callroot,aliasroot,param,pure_parent,elemental_parent,prev,next
 source='module m'//nl//'integer(kind=8)::cache(2)=0'//nl//'contains'//nl// &
 'function put(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer::r'//nl// &
 'cache(n)=n'//nl//'r=n'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x'//nl//'if(any(cache/=0))error stop 1'//nl// &
 'x=put(1)'//nl//'x=put(2)'//nl//'if(any(cache/=[1_8,2_8]))error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0;callroot=0
 do j=1,p%nc
  if(p%code(j)%op/=op_assign)cycle
  s=p%code(j)%symbol
  if(s>0)then
   if(p%symbols(s)%scope<0)pc=j
  endif
 enddo
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%scope==0)callroot=j
 enddo
 s=p%code(pc)%symbol;f=p%code(pc)%scope;rhs=p%code(pc)%a;idx=p%code(pc)%b
 call check(valid_function_module_assignment(p,p%code(pc),f),'bounded ordinary function module element proof')
 call execute_program(p,d);call check(d%code==0,'ordinary function module element assignment with int4-to-int8 conversion')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'independent execution resets module initializer state')
 do k=1,32
  q=base
  select case(k)
  case(1);q%code(pc)%b=0
  case(2);q%code(pc)%c=idx
  case(3);q%code(pc)%d=idx
  case(4);q%code(pc)%third=idx
  case(5);q%code(pc)%scope=0
  case(6);q%code(pc)%component=1
  case(7);q%code(pc)%target=1
  case(8);q%code(pc)%generic_id=1
  case(9);q%code(pc)%bound_type=1
  case(10);q%code(pc)%format='(a)'
  case(11);q%code(pc)%items=[rhs]
  case(12);q%code(pc)%advance_mode=1
  case(13);q%code(pc)%err_expr=idx
  case(14);q%symbols(s)%is_allocatable=.true.
  case(15);q%symbols(s)%is_pointer=.true.
  case(16);q%symbols(s)%is_parameter=.true.
  case(17);q%symbols(s)%scope=f
  case(18);q%symbols(s)%rank=0
  case(19);q%symbols(s)%typ=ty_character
  case(20);q%symbols(s)%real_kind=2
  case(21);q%symbols(s)%upper_bound=3
  case(22);q%procedures(f)%is_pure=.true.
  case(23);q%procedures(f)%is_simple=.true.
  case(24);q%procedures(f)%is_elemental=.true.
  case(25);q%procedures(f)%is_subroutine=.true.
  case(26);q%expressions(rhs)%rank=1
  case(27);q%expressions(rhs)%scope=0
  case(28);q%expressions(rhs)%kind=ex_user_call
  case(29);q%expressions(idx)%typ=ty_real
  case(30);q%expressions(idx)%kind=ex_user_call
  case(31);q%expressions(idx)%left=idx
  case(32);q%expressions(rhs)%left=rhs
  end select
  call check(.not.valid_function_module_assignment(q,q%code(pc),f),'invalid ordinary module permission rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects invalid module assignment')
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects invalid module assignment')
 enddo
 k=0
 do j=1,9
  q=base
  select case(j)
  case(1);q%nu=-1
  case(2);q%nu=size(q%uses)+1
  case(3);q%nm=max_modules+1
  case(4);q%procedures(f)%module_id=q%nm+1
  case(5);q%nu=1;q%uses(1)=q%nm+1
  case(6);q%nu=1;q%uses(1)=1;q%n_only(1)=-1
  case(7)
   q%nu=1;q%uses(1)=1;q%use_only(1)=.true.
   if(allocated(q%only_names))deallocate(q%only_names)
  case(8)
   q%nu=1;q%uses(1)=1;q%use_only(1)=.true.;q%n_only(1)=2
   if(allocated(q%only_names))deallocate(q%only_names)
   allocate(q%only_names(1,1))
  case(9)
   q%nu=1;q%uses(1)=1;q%use_only(1)=.true.;q%n_only(1)=max_only_names+1
   if(allocated(q%only_names))deallocate(q%only_names)
   allocate(q%only_names(max_only_names+1,1))
  end select
  call check(.not.valid_function_module_assignment(q,q%code(pc),f),'malformed visibility tables cannot grant assignment permission')
 enddo
 q=base;next=q%ne+1;q%expressions(next)=q%expressions(rhs)
 q%expressions(next)%kind=ex_literal;q%expressions(next)%symbol=0
 q%expressions(next)%value=value_t(tag=ty_integer,i=1_int64)
 q%ne=next;prev=next
 do j=1,32
  next=q%ne+1;q%expressions(next)=q%expressions(rhs)
  q%expressions(next)%kind=ex_binary;q%expressions(next)%symbol=0;q%expressions(next)%op='+'
  q%expressions(next)%left=prev;q%expressions(next)%right=prev;q%ne=next;prev=next
 enddo
 q%code(pc)%a=prev
 call check(.not.valid_function_module_assignment(q,q%code(pc),f),'shared RHS DAG bounded by permission proof budget')
 d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'overbudget RHS proof rejected before mutation')
 q%expressions(prev)%left=prev
 call check(.not.valid_function_module_assignment(q,q%code(pc),f),'cyclic RHS proof rejected')
 d=diagnostic_t();call execute_program(base,d,constant_index=callroot,constant_value=value)
 call check(d%code/=0.and.index(d%message,'module function call is not a constant expression')>0, &
 'constant evaluator rejects writer call before entry')
 d=diagnostic_t();call execute_program(base,d)
 call check(d%code==0,'fresh normal execution succeeds after constant evaluation failure')
 call compile('module m'//nl//'integer::cache(1)=0'//nl//'contains'//nl// &
 'function writer() result(r)'//nl//'integer::r'//nl//'cache(1)=1'//nl//'r=1'//nl//'end function'//nl// &
 'function wrapper() result(r)'//nl//'integer::r'//nl//'r=writer()'//nl//'end function'//nl// &
 'pure subroutine pure_parent()'//nl//'end subroutine'//nl// &
 'impure elemental subroutine elemental_parent(n)'//nl//'integer,intent(in)::n'//nl//'end subroutine'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::x'//nl//'x=wrapper()'//nl//'end program')
 f=0;pure_parent=0;elemental_parent=0;callroot=0
 do j=1,p%np
  if(p%procedures(j)%name=='writer')f=j
  if(p%procedures(j)%name=='pure_parent')pure_parent=j
  if(p%procedures(j)%name=='elemental_parent')elemental_parent=j
 enddo
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%scope==0)callroot=j
 enddo
 d=diagnostic_t();call execute_program(p,d,constant_index=callroot,constant_value=value)
 call check(d%code/=0.and.index(d%message,'module function call is not a constant expression')>0, &
 'constant evaluator rejects wrapper call before entry')
 d=diagnostic_t();call execute_program(p,d,procedure_index=f,call_stack=[pure_parent],procedure_value=value,argument_values=noargs)
 call check(d%code/=0.and.index(d%message,'module assignment is forbidden in PURE or SIMPLE')>0, &
 'active PURE ancestor independently prevents module write')
 d=diagnostic_t();call execute_program(p,d,procedure_index=f,call_stack=[elemental_parent],procedure_value=value,argument_values=noargs)
 call check(d%code/=0.and.index(d%message,'module assignment is forbidden below ELEMENTAL')>0, &
 'active IMPURE ELEMENTAL ancestor independently prevents new module write')
 d=diagnostic_t();call execute_program(p,d)
 call check(d%code==0,'ordinary wrapper chain permits bounded module assignment')

 call compile('module m'//nl//'integer::memo(0:20,0:20)=0'//nl//'contains'//nl// &
 'recursive function choose(n,k) result(r)'//nl//'integer,intent(in)::n,k'//nl//'integer::r'//nl// &
 'if(k==0.or.k==n)then'//nl//'r=1'//nl//'else if(memo(n,k)/=0)then'//nl//'r=memo(n,k)'//nl// &
 'else'//nl//'r=choose(n-1,k-1)+choose(n-1,k)'//nl//'memo(n,k)=r'//nl// &
 'memo(0,0)=memo(0,0)+1'//nl//'end if'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x,before'//nl//'if(any(memo/=0))error stop 1'//nl// &
 'x=choose(8,3)'//nl//'if(x/=56.or.memo(8,3)/=56)error stop 2'//nl//'before=memo(0,0)'//nl// &
 'x=choose(8,3)'//nl//'if(x/=56.or.memo(0,0)/=before)error stop 3'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'recursive memoization shares module state and reuses cached result')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'recursive memo state resets independently')
 call compile('module m'//nl//'integer::cache(2)=0'//nl//'contains'//nl// &
 'function put(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer,parameter::one=1'//nl// &
 'integer::r'//nl//'cache(one)=n'//nl//'r=n'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x'//nl//'x=cache(1)'//nl//'x=put(1)'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'bounded local parameter index')
 param=0;aliasroot=0;callroot=0
 do j=1,p%ns
  if(p%symbols(j)%name=='one')param=j
 enddo
 do j=1,p%ne
  if(p%expressions(j)%scope/=0)cycle
  if(p%expressions(j)%kind==ex_element)aliasroot=j
  if(p%expressions(j)%kind==ex_user_call)callroot=j
 enddo
 q=p;q%symbols(param)%constant_value%i=2_int64
 d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'stale index parameter cache rejected before assignment')
 q=p;q%expressions(callroot)%args(1)=aliasroot
 d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'module actual alias conflicts with reachable function write')
 print *, 'PASS: function module assignment runtime checks:',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'module assignment fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'module assignment fixture binds')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *, 'FAIL ',trim(label),' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
