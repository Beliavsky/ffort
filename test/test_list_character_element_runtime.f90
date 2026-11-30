! SPDX-License-Identifier: MIT
program test_list_character_element_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(input_unit_t)::inputs(1)
 integer::checks=0,k,j,pc,e,s,indexroot,leaf,statroot
 source='program p'//nl//'integer::u=27,st,i=0'//nl//'character(4)::a(-1:1)'//nl// &
 'a="KEEP"'//nl//'read(u,*,iostat=st)a(i+0)'//nl// &
 'if(st/=0.or.a(0)/="xy  ".or.a(-1)/="KEEP".or.a(1)/="KEEP")error stop 1'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'list CHARACTER element opcode')
 e=p%code(pc)%items(1);s=p%expressions(e)%symbol;indexroot=p%expressions(e)%left
 leaf=p%expressions(indexroot)%left;statroot=p%code(pc)%b
 call check(valid_external_read(p,p%code(pc)),'single CHARACTER element public guard')
 call bind('xy trailing ignored'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'unquoted token committed only to selected element')
 call check(inputs(1)%position==21,'used record consumed including ignored remainder')
 do k=1,30
  q=base
  select case(k)
  case(1);q%code(pc)%items=[e,e]
  case(2);q%expressions(e)%typ=ty_integer
  case(3);q%symbols(s)%typ=ty_integer;q%expressions(e)%typ=ty_integer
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
  end select
  call check(.not.valid_external_read(q,q%code(pc)),'malformed single element rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed element')
  call bind('xy'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects malformed element')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'metadata failure preserves cursor')
 enddo
 k=0
 call token_case("'a b'"//nl,'a b ')
 call token_case('"a""b"'//nl,'a"b ')
 call token_case('2*xy'//nl,'xy  ')
 call token_case(','//nl,'KEEP')
 call token_case('2*'//nl,'KEEP')
 call token_case('/'//nl,'KEEP')
 call token_case("''"//nl,'    ')
 call token_case('abcdef'//nl,'abcd')
 call token_case(nl//'xy'//nl,'xy  ')
 call token_case('xy'//achar(13)//nl,'xy  ')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl//'a="KEEP"'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=-1.or.a(2)/="KEEP")error stop 1'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=1.or.a(2)/="KEEP")error stop 2'//nl//'end program')
 call bind('');call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'EOF and past EOF affect selected element only')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl//'a="KEEP"'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'if(st/=1.or.a(2)/="KEEP")error stop 1'//nl//'end program')
 call bind('0*xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'malformed repeat reports list conversion status')
 call check(inputs(1)%position==6,'conversion error retains established consumed-record position')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl// &
 'a(2)="KEEP"'//nl//'read(u,*,iostat=st)a(1)'//nl//'print *,a(1)'//nl//'end program')
 call bind('/'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'slash preserves undefined selected element rather than defining it')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl//'a="KEEP"'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'print *,a(1)'//nl//'end program')
 call bind('');call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'EOF selected element becomes undefined')
 call compile('program p'//nl//'integer::u=27,st,i=3'//nl//'character(4)::a(2)'//nl// &
 'read(u,*,iostat=st)a(i)'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'bounds fail before first record')
 call bind('xy'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'preflight budget preserves first record')
 call compile('program p'//nl//'character(4),allocatable::a(:)'//nl//'call helper(27,a)'//nl// &
 'if(a(1)/="xy  ".or.a(2)/="zz  ")error stop 1'//nl//'call helper(27,a,"(a)")'//nl// &
 'if(a(1)/="ab c".or.a(2)/="de f")error stop 2'//nl//'contains'//nl// &
 'subroutine helper(u,a,fmt)'//nl//'integer,intent(in)::u'//nl// &
 'character(*),allocatable,intent(out)::a(:)'//nl//'character(*),optional,intent(in)::fmt'//nl// &
 'integer::i,st'//nl//'allocate(a(2))'//nl//'do i=1,2'//nl//'if(present(fmt))then'//nl// &
 'read(u,fmt,iostat=st)a(i)'//nl//'else'//nl//'read(u,*,iostat=st)a(i)'//nl//'end if'//nl// &
 'if(st/=0)error stop 3'//nl//'end do'//nl//'end subroutine'//nl//'end program')
 call bind('xy'//nl//'zz'//nl//'ab cd'//nl//'de fg'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'allocated assumed-length helper both branches execute')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2,2)'//nl//'a="KEEP"'//nl// &
 'read(u,*,iostat=st)a(2,1)'//nl//'if(a(2,1)/="xy  ".or.a(1,1)/="KEEP".or.a(2,2)/="KEEP")error stop 1'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'rank-two address and untouched neighbors')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl//'a="KEEP"'//nl// &
 'read(u,*,iostat=st)a(1)'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'unbound unit never reads host input')
 print *, 'PASS: list CHARACTER element runtime checks:',checks
contains
 subroutine token_case(text,wanted)
  character(*),intent(in)::text,wanted
  call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a(2)'//nl//'a="KEEP"'//nl// &
   'read(u,*,iostat=st)a(1)'//nl//'if(st/=0.or.a(1)/='//"'"//wanted//"'"//'.or.a(2)/="KEEP")error stop 1'//nl//'end program')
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
