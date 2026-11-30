! SPDX-License-Identifier: MIT
program test_dynamic_read_format_runtime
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
 integer::checks=0,k,j,pc,e,s,l
 source='program p'//nl//'integer::u=27,st'//nl//'character(8)::fmt="(A)"'//nl// &
 'character(4)::a(-1:1)'//nl//'a="KEEP"'//nl//'read(u,fmt,iostat=st)a(0)'//nl// &
 'if(st/=0.or.a(0)/="xy  ".or.a(-1)/="KEEP".or.a(1)/="KEEP")error stop 1'//nl//'end program'
 call compile(source);base=p
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'dynamic READ opcode')
 e=p%code(pc)%format_expr;s=p%expressions(e)%symbol;l=p%symbols(s)%length_expr
 call check(valid_read_format(p,e,0),'whole format public proof')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'dynamic formatted CHARACTER element success')
 call check(inputs(1)%position==4,'one record consumed')
 do k=1,38
  q=base
  select case(k)
  case(1);q%code(pc)%format='(a)'
  case(2);q%code(pc)%format_expr=q%ne+1
  case(3);q%expressions(e)%scope=999
  case(4);q%expressions(e)%lexical_block=1
  case(5);q%expressions(e)%kind=ex_literal
  case(6);q%expressions(e)%symbol=q%ns+1
  case(7);q%expressions(e)%typ=ty_integer
  case(8);q%expressions(e)%real_kind=8
  case(9);q%expressions(e)%rank=1
  case(10);q%expressions(e)%extent=1
  case(11);q%expressions(e)%dims(2)=1
  case(12);q%expressions(e)%parenthesized=.true.
  case(13);q%expressions(e)%character_len=9
  case(14);q%expressions(e)%left=e
  case(15);q%expressions(e)%right=e
  case(16);q%expressions(e)%length_expr=e
  case(17);q%expressions(e)%generic_id=1
  case(18);q%expressions(e)%bound_type=1
  case(19);q%expressions(e)%constructor_owner=1
  case(20);q%expressions(e)%value%tag=ty_character
  case(21);q%expressions(e)%value%s='(a)'
  case(22);allocate(q%expressions(e)%args(0))
  case(23);q%symbols(s)%is_pointer=.true.
  case(24);q%symbols(s)%is_allocatable=.true.
  case(25);q%symbols(s)%is_class=.true.
  case(26);q%symbols(s)%is_intrinsic=.true.
  case(27);q%symbols(s)%deferred_character=.true.
  case(28);q%symbols(s)%scope=999
  case(29);q%symbols(s)%is_optional=.true.
  case(30);q%symbols(s)%is_automatic=.true.
  case(31);q%expressions(e)%op='trim'
  case(32);q%code(pc)%items=[q%code(pc)%items(1),q%code(pc)%items(1)]
  case(33);q%symbols(s)%character_len=9;q%expressions(e)%character_len=9
  case(34);q%symbols(s)%lower_expr=l
  case(35);q%symbols(s)%upper_expr2=l
  case(36);q%symbols(s)%length_expr=e
  case(37);q%expressions(l)%value%i=9
  case(38);q%expressions(l)%scope=999
  end select
  call check(.not.valid_external_read(q,q%code(pc)),'malformed dynamic READ rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed dynamic format')
  call bind('xy'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects malformed dynamic format')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'malformed format preserves cursor')
 enddo
 k=0
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a,fmt="(I0)"'//nl// &
 'read(u,fmt,iostat=st)a'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'unsupported runtime format fails closed')
 call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'bad runtime format preserves record')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::a,fmt'//nl// &
 'read(u,fmt,iostat=st)a'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'undefined format fails before record')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(4)::fmt="(a)"'//nl// &
 'read(u,fmt,iostat=st)fmt'//nl//'if(fmt/="xy  ".or.st/=0)error stop 1'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'format/destination alias captures original text')
 call compile('program p'//nl//'character(4),allocatable::a(:)'//nl//'call helper(27,a,"(a)")'//nl// &
 'if(size(a)/=2.or.a(1)/="xy  ".or.a(2)/="zz  ")error stop 1'//nl//'contains'//nl// &
 'subroutine helper(u,a,fmt)'//nl//'integer,intent(in)::u'//nl// &
 'character(*),allocatable,intent(out)::a(:)'//nl//'character(*),optional,intent(in)::fmt'//nl// &
 'integer::i,st'//nl//'allocate(a(2))'//nl//'do i=1,2'//nl//'if(present(fmt))then'//nl// &
 'read(u,fmt,iostat=st)a(i)'//nl//'if(st/=0)error stop 2'//nl//'end if'//nl//'end do'//nl// &
 'end subroutine'//nl//'end program')
 call bind('xy'//nl//'zz'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'assumed-length allocatable output helper with optional format')
 call check(inputs(1)%position==7,'helper reads exactly two records')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(3),parameter::fmt="(a)"'//nl// &
 'character(4)::a'//nl//'read(u,fmt,iostat=st)a'//nl//'if(a/="xy  ")error stop 1'//nl//'end program')
 call bind('xy'//nl);call execute_program(p,d,input_units=inputs);call check(d%code==0,'parameter format')
 do j=1,p%ns
  if(p%symbols(j)%name=='fmt')s=j
 enddo
 q=p;q%symbols(s)%constant_value%s='(i)'
 call bind('xy'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'forged format cache rejected before input')
 call compile('program p'//nl//'integer::u=27,st'//nl//'character(3)::fmt="(a)"'//nl// &
 'character(4)::a(2)'//nl//'a="KEEP"'//nl//'read(u,fmt,iostat=st)a(1)'//nl// &
 'if(st/=-1.or.a(2)/="KEEP")error stop 1'//nl//'read(u,fmt,iostat=st)a(1)'//nl// &
 'if(st/=1.or.a(2)/="KEEP")error stop 2'//nl//'end program')
 call bind('');call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'EOF and past EOF status preserve other element')
 call bind('xy'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'budget failure before input commit')
 print *, 'PASS: dynamic READ format runtime checks:',checks
contains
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
