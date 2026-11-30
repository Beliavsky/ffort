! SPDX-License-Identifier: MIT
program test_mixed_row_read_runtime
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
 integer::checks=0,k,j,pc,e,s,c,cs,ix,st
 source='program p'//nl//'integer::u=27,st,i=1'//nl//'integer::a(2,3)'//nl//'character(2)::c(2)'//nl// &
 'a=-9'//nl//'c="ZZ"'//nl//'read(u,*,iostat=st)c,a(i,:)'//nl// &
 'if(st/=0.or.any(c/=["ab","cd"]).or.any(a(1,:)/=[1,2,3]).or.any(a(2,:)/=-9))error stop 1'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'mixed READ opcode')
 c=p%code(pc)%items(1);e=p%code(pc)%items(2);s=p%expressions(e)%symbol;cs=p%expressions(c)%symbol
 ix=p%expressions(e)%left;st=p%code(pc)%b
 call check(valid_external_read(p,p%code(pc)),'mixed public READ proof')
 call bind('ab cd 1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'prefix then strided row transferred in order')
 call check(inputs(1)%position==13,'single source record consumed')
 do k=1,30
  q=base
  select case(k)
  case(1);q%code(pc)%items=[e,c]
  case(2);q%code(pc)%items=[c,e,c]
  case(3);q%code(pc)%items=[e,e]
  case(4);q%expressions(c)%kind=ex_section
  case(5);q%expressions(c)%rank=0
  case(6);q%expressions(c)%rank=2
  case(7);q%expressions(c)%typ=ty_integer
  case(8);q%expressions(c)%real_kind=8
  case(9);q%expressions(c)%parenthesized=.true.
  case(10);q%expressions(c)%scope=999
  case(11);q%expressions(c)%extent=3
  case(12);q%expressions(c)%dims(1)=2
  case(13);q%expressions(c)%character_len=3
  case(14);q%expressions(c)%value%s='bad'
  case(15);q%expressions(c)%left=ix
  case(16);q%expressions(c)%length_expr=ix
  case(17);q%expressions(c)%generic_id=1
  case(18);q%expressions(c)%bound_type=1
  case(19);q%expressions(c)%constructor_owner=1
  case(20);q%symbols(cs)%is_pointer=.true.
  case(21);q%symbols(cs)%is_parameter=.true.
  case(22);q%symbols(cs)%dummy_intent=1
  case(23);q%symbols(cs)%is_optional=.true.
  case(24);q%symbols(cs)%is_class=.true.
  case(25);q%symbols(cs)%typ=ty_integer
  case(26);q%symbols(cs)%rank=0
  case(27);q%expressions(e)%left=st
  case(28);q%code(pc)%format='(a)'
  case(29);q%expressions(e)%triplet=[.true.,.false.,.false.]
  case(30);q%expressions(ix)%symbol=cs
  end select
  if(k==1)then
   call check(valid_external_read(q,q%code(pc)),'reversed order is structurally supported')
   d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects changed source order')
   call bind('1 2 3 ab cd'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
   call check(d%code==0,'runtime follows structurally valid reversed order')
   call check(inputs(1)%position==13,'reversed transfer consumes one record')
   cycle
  endif
  if(k==2.or.k==3)then
   call check(valid_external_read(q,q%code(pc)),'repeated array is structurally supported')
  else
   call check(.not.valid_external_read(q,q%code(pc)),'malformed mixed READ rejected')
  end if
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects mixed metadata')
  call bind('ab cd 1 2 3'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects mixed metadata')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'all target metadata preflight precedes input')
 enddo
 k=0
 call mixed_case('integer','2*ab'//nl//'3*1'//nl,'["ab","ab"]','[1,1,1]')
 call mixed_case('integer','ab, ,1, ,3'//nl,'["ab","ZZ"]','[1,-9,3]')
 call mixed_case('integer','ab /'//nl,'["ab","ZZ"]','[-9,-9,-9]')
 call mixed_case('integer','ab cd 1 /'//nl,'["ab","cd"]','[1,-9,-9]')
 call mixed_case('integer(kind=8)','ab cd 1 2 3'//nl,'["ab","cd"]','[1_8,2_8,3_8]')
 call mixed_case('real','ab cd 1.5 2.5 3.5'//nl,'["ab","cd"]','[1.5,2.5,3.5]')
 call mixed_case('real(kind=8)','ab cd 1.5 2.5 3.5'//nl,'["ab","cd"]','[1.5_8,2.5_8,3.5_8]')
 call mixed_case('integer',"'a b' cd 1 2 3"//nl,'["a ","cd"]','[1,2,3]')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'character(2)::c(2)'//nl// &
 'a=-9'//nl//'c="ZZ"'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl// &
 'if(st/=1.or.any(a(2,:)/=-9))error stop 1'//nl//'end program')
 call bind('ab cd 1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==15,'partial numeric conversion retains consumed-record semantics')
 call bind('5*1'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'cross-type repeat retains nonzero status boundary')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'character(2)::c(2)'//nl// &
 'a=-9'//nl//'c="ZZ"'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl//'print *,c(1)'//nl//'end program')
 call bind('ab cd 1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'conversion error undefines previously transferred prefix too')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'character(2)::c(2)'//nl// &
 'a=-9'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl//'if(st/=-1.or.any(a(2,:)/=-9))error stop 1'//nl// &
 'read(u,*,iostat=st)c,a(1,:)'//nl//'if(st/=1)error stop 2'//nl//'end program')
 call bind('ab'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'prefix EOF and past EOF status preserve other rows')
 call bind('ab cd 1'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'row EOF status after complete prefix')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'character(1),allocatable::c(:)'//nl// &
 'allocate(c(0))'//nl//'a=-9'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl// &
 'if(st/=0.or.any(a(1,:)/=[1,2,3]).or.any(a(2,:)/=-9))error stop 1'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'zero allocated prefix consumes no tokens before row')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,0)'//nl//'character(2)::c(2)'//nl// &
 'read(u,*,iostat=st)c,a(1,:)'//nl//'if(st/=0.or.any(c/=["ab","cd"]))error stop 1'//nl//'end program')
 call bind('ab cd ignored'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==15,'empty row consumes only prefix tokens in record')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,0)'//nl//'character(2)::c(0)'//nl// &
 'read(u,*,iostat=st)c,a(1,:)'//nl//'if(st/=0)error stop 1'//nl//'end program')
 call bind('unused'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==8,'both empty targets retain empty READ record semantics')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,0)'//nl//'character(2)::c(2)'//nl// &
 'read(u,*,iostat=st)c,a(3,:)'//nl//'end program')
 call bind('ab cd'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'invalid second target frozen before prefix input')
 call compile('program p'//nl//'integer::a(2,3)'//nl//'character(2)::c(2)'//nl//'a=-9'//nl// &
 'call helper(c,a)'//nl//'if(any(c/=["ab","cd"]).or.any(a(1,:)/=[1,2,3]).or.any(a(2,:)/=-9))error stop 1'//nl// &
 'contains'//nl//'subroutine helper(c,a)'//nl//'character(*),intent(out)::c(:)'//nl// &
 'integer,intent(inout)::a(:,:)'//nl//'integer::u=27,st'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl// &
 'end subroutine'//nl//'end program')
 call bind('ab cd 1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'assumed-shape CHARACTER prefix and numeric row copyback')
 call bind('ab cd 1 2 3'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'budget preflight preserves record')
 d=diagnostic_t();call execute_program(base,d);call check(d%code/=0,'unbound mixed READ has no host access')
 print *, 'PASS: mixed row READ runtime checks:',checks
contains
 subroutine mixed_case(decl,text,wanted_c,wanted_a)
  character(*),intent(in)::decl,text,wanted_c,wanted_a
  call compile('program p'//nl//'integer::u=27,st'//nl//decl//'::a(2,3)'//nl//'character(2)::c(2)'//nl// &
   'a=-9'//nl//'c="ZZ"'//nl//'read(u,*,iostat=st)c,a(1,:)'//nl// &
   'if(st/=0.or.any(c/='//wanted_c//').or.any(a(1,:)/='//wanted_a//').or.any(a(2,:)/=-9))error stop 1'//nl//'end program')
  call bind(text);call execute_program(p,d,input_units=inputs);call check(d%code==0,'mixed token and kind semantics')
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
