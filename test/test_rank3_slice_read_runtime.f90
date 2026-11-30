! SPDX-License-Identifier: MIT
program test_rank3_slice_read_runtime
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
 integer::checks=0,k,j,pc,e,s,ix1,ix2,st,bound,prev,next
 source='program p'//nl//'integer::u=27,st,i=-1,j=2'//nl//'integer::a(-1:0,2:3,4:6)'//nl// &
 'character(2)::c(1)'//nl//'a=-9'//nl//'read(u,*,iostat=st)c,a(i+0,j+0,:)'//nl// &
 'if(st/=0.or.c(1)/="ab".or.any(a(-1,2,:)/=[1,2,3]))error stop 1'//nl// &
 'if(any(a(0,2,:)/=-9).or.any(a(-1,3,:)/=-9).or.any(a(0,3,:)/=-9))error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 e=p%code(pc)%items(2);s=p%expressions(e)%symbol;ix1=p%expressions(e)%left;ix2=p%expressions(e)%left2
 st=p%code(pc)%b;bound=p%symbols(s)%upper_expr3
 call check(valid_external_read(p,p%code(pc)),'canonical mixed rank3 slice')
 call bind('ab 1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'nonunit rank3 bounds and strided last-axis order')
 do k=1,36
  q=base
  select case(k)
  case(1);q%expressions(e)%left2=0
  case(2);q%expressions(e)%left2=e
  case(3);q%expressions(e)%left2=st
  case(4);q%expressions(e)%left=st
  case(5);q%expressions(e)%right2=ix1
  case(6);q%expressions(e)%stride2=ix1
  case(7);q%expressions(e)%left3=ix1
  case(8);q%expressions(e)%right3=ix1
  case(9);q%expressions(e)%stride3=ix1
  case(10);q%expressions(e)%third=ix1
  case(11);q%expressions(e)%triplet=[.false.,.true.,.false.]
  case(12);q%expressions(e)%triplet=[.true.,.false.,.false.]
  case(13);q%expressions(e)%rank=2
  case(14);q%expressions(e)%extent=3
  case(15);q%expressions(e)%dims(3)=3
  case(16);q%expressions(e)%parenthesized=.true.
  case(17);q%expressions(e)%scope=999
  case(18);q%expressions(e)%lexical_block=1
  case(19);q%expressions(e)%generic_id=1
  case(20);q%expressions(e)%bound_binding=1
  case(21);q%expressions(e)%value%i=1
  case(22);q%symbols(s)%rank=2
  case(23);q%symbols(s)%is_pointer=.true.
  case(24);q%symbols(s)%is_optional=.true.
  case(25);q%symbols(s)%upper_bound3=7
  case(26);q%expressions(bound)%value%i=7
  case(27);q%expressions(bound)%scope=999
  case(28);q%symbols(s)%lower_expr3=st
  case(29);q%expressions(ix2)%left=ix2
  case(30);q%expressions(ix2)%real_kind=8
  case(31);q%expressions(ix2)%lexical_block=1
  case(32);q%expressions(ix2)%kind=ex_user_call
  case(33);q%expressions(e)%character_len=1
  case(34);q%code(pc)%items=[e,e]
  case(35);q%code(pc)%format='(a)'
  case(36);q%expressions(e)%right=ix1
  end select
  call check(.not.valid_external_read(q,q%code(pc)),'malformed rank3 READ rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects rank3 metadata')
  call bind('ab 1 2 3'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects rank3 metadata')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'both indices/shape preflight precedes prefix input')
 enddo
 k=0
 call slice_case('integer','1,,3'//nl,'[1,-9,3]')
 call slice_case('integer','1 /'//nl,'[1,-9,-9]')
 call slice_case('integer(kind=8)','3*7'//nl,'[7_8,7_8,7_8]')
 call slice_case('real','1.5'//nl//'2.5 3.5'//nl,'[1.5,2.5,3.5]')
 call slice_case('real(kind=8)','1.5 2.5 3.5'//nl,'[1.5_8,2.5_8,3.5_8]')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,2,:)'//nl//'if(st/=1.or.any(a(2,2,:)/=-9).or.any(a(:,1,:)/=-9))error stop 1'//nl//'end program')
 call bind('1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==9,'conversion error preserves unselected slices and consumes record')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,2,:)'//nl//'if(st/=-1.or.any(a(2,2,:)/=-9))error stop 1'//nl// &
 'read(u,*,iostat=st)a(1,2,:)'//nl//'if(st/=1)error stop 2'//nl//'end program')
 call bind('1'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'slice EOF and past EOF status')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,2,:)'//nl//'print *,a(1,2,1)'//nl//'end program')
 call bind('1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'failed slice prefix becomes undefined')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2,0)'//nl// &
 'read(u,*,iostat=st)a(1,2,:)'//nl//'if(st/=0)error stop 1'//nl//'end program')
 call bind('unused'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==8,'zero final extent retains empty READ record consumption')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,2,0)'//nl// &
 'read(u,*,iostat=st)a(1,3,:)'//nl//'end program')
 call bind('unused'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'zero final extent still checks second scalar bound')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(0,2,3)'//nl// &
 'read(u,*,iostat=st)a(1,1,:)'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'zero first extent rejects scalar selection before input')
 call compile('program p'//nl//'integer,allocatable::a(:,:,:)'//nl//'integer::u=27,st'//nl// &
 'allocate(a(2,2,3))'//nl//'a=-9'//nl//'read(u,*,iostat=st)a(2,1,:)'//nl// &
 'if(any(a(2,1,:)/=[1,2,3]).or.any(a(1,1,:)/=-9))error stop 1'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'allocated rank3 slice storage')
 call alias_case('i,j,st',.true.)
 call alias_case('i,j,i',.false.)
 call alias_case('i,j,j',.false.)
 q=base;prev=q%expressions(ix2)%right
 do j=1,32
  next=q%ne+1;q%expressions(next)=q%expressions(ix2)
  q%expressions(next)%left=prev;q%expressions(next)%right=prev;q%ne=next;prev=next
 enddo
 next=q%ne+1;q%expressions(next)=q%expressions(e);q%expressions(next)%left2=prev
 q%ne=next;q%code(pc)%items=[q%code(pc)%items(1),next]
 call check(valid_external_read(q,q%code(pc)),'second-index shared DAG has bounded public proof')
 call bind('ab 1 2 3'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs,max_steps=100_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'second-index DAG alias walk terminates before prefix input')
 call bind('ab 1 2 3'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'budget preflight preserves input')
 d=diagnostic_t();call execute_program(base,d);call check(d%code/=0,'unbound rank3 READ has no host access')
 print *, 'PASS: rank3 slice READ runtime checks:',checks
contains
 subroutine slice_case(decl,text,wanted)
  character(*),intent(in)::decl,text,wanted
  call compile('program p'//nl//'integer::u=27,st'//nl//decl//'::a(2,2,3)'//nl//'a=-9'//nl// &
   'read(u,*,iostat=st)a(1,2,:)'//nl//'if(st/=0.or.any(a(1,2,:)/='//wanted//').or.any(a(2,2,:)/=-9))error stop 1'//nl//'end program')
  call bind(text);call execute_program(p,d,input_units=inputs);call check(d%code==0,'standalone slice kind/token semantics')
 end subroutine
 subroutine alias_case(actuals,success)
  character(*),intent(in)::actuals
  logical,intent(in)::success
  call compile('program p'//nl//'integer::i=1,j=2,st'//nl//'integer::a(2,2,3)'//nl//'a=-9'//nl// &
   'call helper(a,'//actuals//')'//nl//'contains'//nl//'subroutine helper(a,i,j,st)'//nl// &
   'integer,intent(inout)::a(:,:,:),i,j,st'//nl//'integer::u=27'//nl// &
   'read(u,*,iostat=st)a(i,j,:)'//nl//'end subroutine'//nl//'end program')
  call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
  if(success)then
   call check(d%code==0,'distinct assumed-shape dummy index/status storage accepted')
  else
   call check(d%code/=0.and.inputs(1)%position==1,'either scalar index cannot alias IOSTAT actual storage')
  end if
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
