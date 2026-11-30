! SPDX-License-Identifier: MIT
program test_list_numeric_element_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,decl
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(input_unit_t)::inputs(1)
 integer::checks=0,k,j,pc,e,s,indexroot,leaf,statroot,prev,next,param_s,powerroot,exp_root,readpc,targetroot
 source='program p'//nl//'integer::u=27,st,i=0'//nl//'integer::a(-1:1)'//nl// &
 'a=-9'//nl//'read(u,*,iostat=st)a(i+0)'//nl// &
 'if(st/=0.or.a(0)/=42.or.a(-1)/=-9.or.a(1)/=-9)error stop 1'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'list numeric element opcode')
 e=p%code(pc)%items(1);s=p%expressions(e)%symbol;indexroot=p%expressions(e)%left
 leaf=p%expressions(indexroot)%left;statroot=p%code(pc)%b
 call check(valid_external_read(p,p%code(pc)),'single numeric element public guard')
 call bind('42 trailing ignored'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'unquoted token committed only to selected element')
 call check(inputs(1)%position==21,'used record consumed including ignored remainder')
 do k=1,38
  q=base
  select case(k)
  case(1);q%code(pc)%items=[e,e]
  case(2);q%expressions(e)%typ=ty_real
  case(3);q%symbols(s)%typ=ty_logical;q%expressions(e)%typ=ty_logical
  case(4);q%expressions(e)%rank=1
  case(5);q%expressions(e)%scope=999
  case(6);q%expressions(e)%parenthesized=.true.
  case(7);q%expressions(e)%left=q%ne+1
  case(8);q%expressions(e)%left=statroot
  case(9);q%expressions(indexroot)%left=indexroot
  case(10);q%expressions(indexroot)%rank=1
  case(11);q%expressions(indexroot)%real_kind=2
  case(12);q%expressions(leaf)%symbol=q%ns+1
  case(13);q%expressions(leaf)%scope=999
  case(14);q%expressions(leaf)%kind=ex_user_call
  case(15);q%expressions(e)%generic_id=1
  case(16);q%expressions(e)%bound_type=1
  case(17);q%expressions(e)%length_expr=leaf
  case(18);q%expressions(e)%constructor_owner=1
  case(19);q%expressions(e)%intrinsic_mask=1
  case(20);q%expressions(e)%value%i=1
  case(21);q%expressions(e)%value%s='x'
  case(22);q%expressions(e)%right=leaf
  case(23);q%expressions(e)%stride=leaf
  case(24);q%expressions(e)%character_len=5
  case(25);q%symbols(s)%is_pointer=.true.
  case(26);q%symbols(s)%is_parameter=.true.
  case(27);q%symbols(s)%dummy_intent=1
  case(28);q%symbols(s)%is_class=.true.
  case(29);q%symbols(s)%scope=999
  case(30);q%code(pc)%a=indexroot
  case(31);q%symbols(s)%upper_bound=2
  case(32);q%expressions(e)%lexical_block=1
  case(33);q%expressions(indexroot)%lexical_block=1
  case(34);q%symbols(s)%scope=-1
  case(35);q%symbols(s)%is_automatic=.true.
  case(36);q%symbols(s)%is_optional=.true.
  case(37);q%symbols(s)%upper_bound2=2
  case(38);q%ne=max_expressions+1
  end select
  call check(.not.valid_external_read(q,q%code(pc)),'malformed single element rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed element')
  call bind('42'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects malformed element')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'metadata failure preserves cursor')
 enddo
 k=0
 call token_case('+42'//nl,'42')
 call token_case('2*42'//nl,'42')
 call token_case(','//nl,'-9')
 call token_case('2*'//nl,'-9')
 call token_case('/'//nl,'-9')
 call token_case(nl//'42'//nl,'42')
 call token_case('42'//achar(13)//nl,'42')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=-1.or.a(2)/=-9)error stop 1'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=1.or.a(2)/=-9)error stop 2'//nl//'end program')
 call bind('');call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'EOF and past EOF affect selected element only')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=1.or.a(2)/=-9)error stop 1'//nl//'end program')
 call bind('0*42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'malformed repeat reports list conversion status')
 call check(inputs(1)%position==6,'conversion error retains established consumed-record position')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl// &
 'a(2)=-9'//nl//'read(u,*,iostat=st)a(1)'//nl//'print *,a(1)'//nl//'end program')
 call bind('/'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'slash preserves undefined selected element rather than defining it')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'print *,a(1)'//nl//'end program')
 call bind('');call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'EOF selected element becomes undefined')
 call compile('program p'//nl//'integer::u=27,st,i=3'//nl//'integer::a(2)'//nl// &
 'read(u,*,iostat=st)a(i)'//nl//'end program')
 call bind('42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'bounds fail before first record')
 call bind('42'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'preflight budget preserves first record')
 call compile('program p'//nl//'real(8),allocatable::a(:)'//nl//'call helper(27,a)'//nl// &
 'if(any(a/=[42,43]))error stop 1'//nl//'contains'//nl//'subroutine helper(u,a)'//nl// &
 'integer,intent(in)::u'//nl//'real(8),allocatable,intent(out)::a(:)'//nl//'integer::i,st'//nl// &
 'allocate(a(2))'//nl//'do i=1,2'//nl//'read(u,*,iostat=st)a(i)'//nl// &
 'if(st/=0)error stop 3'//nl//'end do'//nl//'end subroutine'//nl//'end program')
 call bind('42'//nl//'43'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'allocated numeric helper selected elements execute')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(2,1)'//nl//'if(a(2,1)/=42.or.a(1,1)/=-9.or.a(2,2)/=-9)error stop 1'//nl//'end program')
 call bind('42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'rank-two address and untouched neighbors')
 do k=1,4
  select case(k)
  case(1);decl='integer'
  case(2);decl='integer(8)'
  case(3);decl='real'
  case(4);decl='real(8)'
  end select
  call compile('program p'//nl//'integer::u=27,st'//nl//decl//'::a(-1:0,3:4,5:6)'//nl// &
  'a=-9'//nl//'read(u,*,iostat=st)a(0,3,6)'//nl// &
  'if(st/=0.or.a(0,3,6)/=42.or.count(a==-9)/=7)error stop 1'//nl//'end program')
  call bind('42'//nl);call execute_program(p,d,input_units=inputs)
  call check(d%code==0,'numeric kinds rank-three lower bounds and untouched neighbors')
 enddo
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'unbound unit never reads host input')
 call compile('program p'//nl//'integer::i=1,st'//nl//'integer::a(4)'//nl//'a=-9'//nl// &
 'call helper(a(1:4:2),i,st)'//nl//'if(st/=0.or.a(1)/=42.or.any(a(2:)/=-9))error stop 1'//nl// &
 'contains'//nl//'subroutine helper(a,i,st)'//nl//'integer,intent(inout)::a(:),i,st'//nl// &
 'integer::u=27'//nl//'read(u,*,iostat=st)a(i)'//nl//'end subroutine'//nl//'end program')
 call bind('42'//nl);d=diagnostic_t();call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'assumed-shape strided copyback preserves unrelated elements')
 call compile('program p'//nl//'integer::i=1'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
 'call helper(a,i,i)'//nl//'contains'//nl//'subroutine helper(a,i,st)'//nl// &
 'integer,intent(inout)::a(:),i,st'//nl//'integer::u=27'//nl// &
 'read(u,*,iostat=st)a(i)'//nl//'end subroutine'//nl//'end program')
 call bind('42'//nl);d=diagnostic_t();call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1.and. &
 index(d%message,'overlapping actual arguments with a writable dummy')>0, &
 'general actual-alias rejection prevents shared index IOSTAT input')
 q=base;prev=q%expressions(indexroot)%right
 do j=1,32
  next=q%ne+1;q%expressions(next)=q%expressions(indexroot)
  q%expressions(next)%left=prev;q%expressions(next)%right=prev
  q%ne=next;prev=next
 enddo
 next=q%ne+1;q%expressions(next)=q%expressions(e);q%expressions(next)%left=prev
 q%ne=next;q%code(pc)%items=[next]
 call check(valid_external_read(q,q%code(pc)),'shared arithmetic DAG remains bounded valid proof')
 call bind('42'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs,max_steps=100_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'shared DAG alias traversal bounded before input')
 call compile('program p'//nl//'integer,parameter::n=2**3,k=2**1'//nl// &
 'integer::u=27,st,a(n)'//nl//'a=-9'//nl//'read(u,*,iostat=st)a(k)'//nl// &
 'if(st/=0.or.a(2)/=42.or.count(a==-9)/=7)error stop 1'//nl//'end program')
 call bind('42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'nonnegative integer powers in bound and parameter index')
 param_s=0;readpc=0
 do j=1,p%ns
  if(p%symbols(j)%name=='n')param_s=j
 enddo
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)readpc=j
 enddo
 powerroot=p%symbols(param_s)%initializer_expr;exp_root=p%expressions(powerroot)%right
 targetroot=p%code(readpc)%items(1)
 do k=1,8
  q=p
  select case(k)
  case(1);q%expressions(exp_root)%value%i=64
  case(2);q%expressions(exp_root)%value%i=-1
  case(3);q%symbols(param_s)%constant_value%i=9
  case(4);q%symbols(q%expressions(targetroot)%symbol)%upper_bound=9
  case(5);q%expressions(exp_root)%scope=1
  case(6);q%expressions(powerroot)%left=powerroot
  case(7);q%expressions(powerroot)%real_kind=8
  case(8);q%expressions(exp_root)%real_kind=8;q%expressions(exp_root)%value%real_kind=8
  end select
  call check(.not.valid_external_read(q,q%code(readpc)),'invalid power bound proof rejected')
  call bind('42'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0.and.inputs(1)%position==1,'invalid power cannot consume first record')
 enddo
 call compile('program p'//nl//'integer::u=27,st,a(0**0)'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=0.or.a(1)/=42)error stop 1'//nl//'end program')
 call bind('42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'zero exponent proof agrees with evaluator including zero base')
 call compile('program p'//nl//'integer,parameter::n=10**5'//nl//'real(8)::a(n)'//nl// &
 'integer::u=27,st,i'//nl//'i=1'//nl//'read(u,*,iostat=st)a(i)'//nl// &
 'if(st/=0.or.a(1)/=42)error stop 1'//nl//'end program')
 call bind('42'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'utility-shaped hundred-thousand parameter power bound')
 print *, 'PASS: list numeric element runtime checks:',checks
contains
 subroutine token_case(text,wanted)
  character(*),intent(in)::text,wanted
  call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2)'//nl//'a=-9'//nl// &
   'read(u,*,iostat=st)a(1)'//nl//'if(st/=0.or.a(1)/='//wanted//'.or.a(2)/=-9)error stop 1'//nl//'end program')
  call bind(text);call execute_program(p,d,input_units=inputs);call check(d%code==0,'list token semantics')
 end subroutine
 subroutine bind(text)
  character(*),intent(in)::text
  inputs(1)%unit=27;inputs(1)%data=text;inputs(1)%position=1;inputs(1)%endfile=.false.
 end subroutine
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'fixture binds')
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
