! SPDX-License-Identifier: MIT
program test_expression_capacity_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,line
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(value_t)::value
 type(input_unit_t)::inputs(1)
 integer::checks=0,k,j,pc,e,s,st,root,lit,original_ne
 call check(max_expressions==131072,'bounded expression capacity is 131072')
 call check(max_instructions==32768.and.max_array_elements==1000000,'instruction capacity32768 and array limit unchanged')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'if(any(a(1,:)/=[1,2,3]))error stop 1'//nl//'end program')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 e=p%code(pc)%items(1);st=p%expressions(p%code(pc)%b)%symbol
 original_ne=p%ne
 call pad(p,max_expressions)
 call check(valid_external_read_row(p,e,0,st,p%code(pc)%items),'row proof at capacity uses bounded heap marks')
 inputs(1)%unit=27;inputs(1)%data='1 2 3'//nl
 call execute_program(p,d,input_units=inputs);call check(d%code==0,'full-capacity runtime tables execute bounded row')
 base=p
 q=base;q%ne=original_ne
 deallocate(q%expressions);allocate(q%expressions(original_ne));q%expressions=base%expressions(:original_ne)
 d=diagnostic_t();inputs(1)%position=1;inputs(1)%endfile=.false.
 call execute_program(q,d,input_units=inputs)
 call check(d%code==0,'compact physical expression storage matching active count remains valid')
 do k=1,7
  q=base
  select case(k)
  case(1);q%ne=-1
  case(2);q%ne=max_expressions+1
  case(3);deallocate(q%expressions)
  case(4);deallocate(q%expressions);allocate(q%expressions(max_expressions-1))
  case(5);deallocate(q%expressions);allocate(q%expressions(max_expressions+1))
  case(6);deallocate(q%expressions);allocate(q%expressions(0:max_expressions-1));q%expressions(:)=base%expressions
  case(7);deallocate(q%expressions);allocate(q%expressions(2:max_expressions+1));q%expressions(:)=base%expressions
  end select
  call check(.not.valid_external_read_row(q,e,0,st,q%code(pc)%items),'row capacity guard rejects malformed tables')
  call check(.not.valid_internal_read(q,q%code(pc)),'section capacity guard rejects malformed tables')
  call check(.not.valid_external_read_element(q,e,1,0,st),'external element guard rejects malformed tables')
  call check(.not.valid_internal_read_element(q,e,1,0,st,q%code(pc)%items),'internal element guard rejects malformed tables')
  d=diagnostic_t();inputs(1)%position=1;inputs(1)%endfile=.false.
  call execute_program(q,d,input_units=inputs)
  call check(d%code/=0.and.inputs(1)%position==1,'runtime malformed capacity fails before input')
 enddo
 k=0
 q=base;q%expressions(max_expressions)%value%i=42_int64
 d=diagnostic_t();call execute_program(q,d,constant_index=max_expressions,constant_value=value)
 call check(d%code==0.and.value%i==42_int64,'highest admitted expression index evaluates')
 call compile('program p'//nl//'character(5)::buf="1 2 3"'//nl//'integer::a(3),st'//nl// &
 'read(buf,*,iostat=st)a(:)'//nl//'if(any(a/=[1,2,3]))error stop 1'//nl//'end program')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 e=p%code(pc)%items(1);st=p%expressions(p%code(pc)%b)%symbol
 call pad(p,22000)
 call check(valid_internal_read(p,p%code(pc)),'internal section heap proof above old capacity')
 call execute_program(p,d);call check(d%code==0,'internal section with enlarged tables')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl// &
 'read(u,"(a)",iostat=st)a(1)'//nl//'if(a(1)/="xy  ")error stop 1'//nl//'end program')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 e=p%code(pc)%items(1);s=p%expressions(e)%symbol;st=p%expressions(p%code(pc)%b)%symbol
 call pad(p,22000)
 call check(valid_external_read_element(p,e,s,0,st),'external element heap proof above old capacity')
 inputs(1)%data='xy'//nl;inputs(1)%position=1;inputs(1)%endfile=.false.
 call execute_program(p,d,input_units=inputs);call check(d%code==0,'external element with enlarged tables')
 call compile('program p'//nl//'character(3)::buf(1)'//nl//'integer::n,st'//nl//'buf(1)="123"'//nl// &
 'read(buf(1),*,iostat=st)n'//nl//'if(n/=123)error stop 1'//nl//'end program')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 e=p%code(pc)%a;s=p%expressions(e)%symbol;st=p%expressions(p%code(pc)%b)%symbol
 call pad(p,22000)
 call check(valid_internal_read_element(p,e,s,0,st,p%code(pc)%items),'internal element declaration heaps above old capacity')
 call execute_program(p,d);call check(d%code==0,'internal element with enlarged tables')
 ! More than20000 genuine shallow expressions, but only a few active calls.
 ! An uncalled routine holds the expressions without generating output.
 source='program p'//nl//'call descend(6)'//nl//'contains'//nl// &
 'recursive subroutine descend(n)'//nl//'integer,intent(in)::n'//nl// &
 'if(n>0)call descend(n-1)'//nl//'end subroutine'//nl//'subroutine unused()'//nl
 line='print *'
 do j=1,50
  line=line//',1'
 enddo
 do j=1,420
  source=source//line//nl
 enddo
 source=source//'end subroutine'//nl//'end program'
 call compile(source)
 call check(p%ne>20000.and.p%ne<max_expressions,'real shallow source exceeds old expression limit')
 call execute_program(p,d,max_steps=100000_int64)
 call check(d%code==0,'moderate recursive frames above old capacity use heap bookkeeping')
 print *, 'PASS: expression capacity runtime checks:',checks
contains
 subroutine pad(prog,count)
  type(program_t),intent(inout)::prog
  integer,intent(in)::count
  integer::n,literal
  type(expr_t),allocatable::grown(:)
  literal=0
  do n=1,prog%ne
   if(prog%expressions(n)%kind==ex_literal.and.prog%expressions(n)%typ==ty_integer)literal=n
  enddo
  call check(literal>0,'capacity fixture has canonical INTEGER literal')
  if(size(prog%expressions)<count)then
   allocate(grown(count))
   grown(:prog%ne)=prog%expressions(:prog%ne)
   call move_alloc(grown,prog%expressions)
  endif
  do n=prog%ne+1,count
   prog%expressions(n)=prog%expressions(literal)
  enddo
  prog%ne=count
 end subroutine
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'capacity fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'capacity fixture binds')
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
