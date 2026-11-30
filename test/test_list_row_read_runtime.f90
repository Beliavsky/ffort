! SPDX-License-Identifier: MIT
program test_list_row_read_runtime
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
 integer::checks=0,k,j,pc,e,s,ix,leaf,st,l,prev,next
 source='program p'//nl//'integer::u=27,st,i=0'//nl//'integer::a(-1:1,4:6)'//nl// &
 'a=-9'//nl//'read(u,*,iostat=st)a(i+0,:)'//nl// &
 'if(st/=0.or.any(a(0,:)/=[1,2,3]).or.any(a(-1,:)/=-9).or.any(a(1,:)/=-9))error stop 1'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'row READ opcode')
 e=p%code(pc)%items(1);s=p%expressions(e)%symbol;ix=p%expressions(e)%left
 leaf=p%expressions(ix)%left;st=p%code(pc)%b;l=p%symbols(s)%upper_expr2
 call check(valid_external_read_row(p,e,0,p%expressions(st)%symbol,p%code(pc)%items),'public row proof')
 call check(.not.valid_external_read_row(p,e,0,-1,p%code(pc)%items),'negative IOSTAT identity rejected')
 call check(.not.valid_external_read_row(p,e,0,p%ns+1,p%code(pc)%items),'oversized IOSTAT identity rejected')
 call check(.not.valid_external_read_row(p,e,0,0,[ix]),'row root differs from sole target')

 call bind('1 2 3 trailing'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'nonunit lower bounds and strided column-major row')
 do k=1,38
  q=base
  select case(k)
  case(1);q%code(pc)%items=[e,e]
  case(2);q%expressions(e)%typ=ty_character
  case(3);q%expressions(e)%rank=2
  case(4);q%expressions(e)%extent=3
  case(5);q%expressions(e)%dims(1)=3
  case(6);q%expressions(e)%parenthesized=.true.
  case(7);q%expressions(e)%scope=999
  case(8);q%expressions(e)%lexical_block=1
  case(9);q%expressions(e)%left=st
  case(10);q%expressions(e)%right=leaf
  case(11);q%expressions(e)%stride=leaf
  case(12);q%expressions(e)%left2=leaf
  case(13);q%expressions(e)%right2=leaf
  case(14);q%expressions(e)%stride2=leaf
  case(15);q%expressions(e)%triplet=[.true.,.false.,.false.]
  case(16);q%expressions(e)%generic_id=1
  case(17);q%expressions(e)%bound_type=1
  case(18);q%expressions(e)%length_expr=leaf
  case(19);q%expressions(e)%constructor_owner=1
  case(20);q%expressions(e)%value%i=1
  case(21);q%symbols(s)%is_pointer=.true.
  case(22);q%symbols(s)%is_parameter=.true.
  case(23);q%symbols(s)%dummy_intent=1
  case(24);q%symbols(s)%is_optional=.true.
  case(25);q%symbols(s)%rank=1
  case(26);q%symbols(s)%upper_bound2=7
  case(27);q%expressions(l)%value%i=7
  case(28);q%symbols(s)%lower_expr3=leaf
  case(29);q%expressions(ix)%left=ix
  case(30);q%expressions(ix)%real_kind=8
  case(31);q%expressions(leaf)%kind=ex_user_call
  case(32);q%expressions(leaf)%symbol=p%expressions(st)%symbol
  case(33);q%expressions(ix)%lexical_block=1
  case(34);q%expressions(e)%left=e
  case(35);q%expressions(e)%character_len=1
  case(36);allocate(q%expressions(e)%args(0))
  case(37);q%code(pc)%format='(a)'
  case(38);q%code(pc)%a=ix
  end select
  if(k==1.or.(k>=12.and.k<=14))then
   call check(valid_external_read(q,q%code(pc)),'repeated array or changed section is structurally supported')
  else
   call check(.not.valid_external_read(q,q%code(pc)),'malformed row rejected')
  end if
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects forged row')
  if(k>=12.and.k<=14)cycle  ! Legal shape, but not a source-authenticated transfer.
  call bind('1 2 3'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects malformed row')
  call check(inputs(1)%position==1.and..not.inputs(1)%endfile,'malformed row preserves input')
 enddo
 k=0
 q=base;prev=q%expressions(ix)%right
 do j=1,32
  next=q%ne+1
  q%expressions(next)=q%expressions(ix)
  q%expressions(next)%left=prev;q%expressions(next)%right=prev
  q%ne=next;prev=next
 enddo
 ! Append a canonical row root after its shared arithmetic DAG.
 next=q%ne+1;q%expressions(next)=q%expressions(e);q%expressions(next)%left=prev
 q%ne=next;q%code(pc)%items=[next]
 call check(valid_external_read(q,q%code(pc)),'bounded shared-child DAG is valid public row IR')
 call bind('1 2 3'//nl);d=diagnostic_t();call execute_program(q,d,input_units=inputs,max_steps=100_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'shared DAG alias preflight terminates under execution budget')
 q=base
 q%symbols(s)%lower_bound2=huge(0_int64);q%symbols(s)%upper_bound2=-huge(0_int64)
 j=q%symbols(s)%lower_expr2
 q%expressions(j)%real_kind=8;q%expressions(j)%value%real_kind=8;q%expressions(j)%value%i=huge(0_int64)
 j=q%symbols(s)%upper_expr2
 q%expressions(j)%real_kind=8;q%expressions(j)%value%real_kind=8;q%expressions(j)%value%i=-huge(0_int64)
 call check(.not.valid_external_read_row(q,e,0,0,[e]),'extreme inverted empty bounds rejected before arithmetic')
 call row_case('integer','1, ,3'//nl,'[1,-9,3]')
 call row_case('integer','2*4,5'//nl,'[4,4,5]')
 call row_case('integer','1 /'//nl,'[1,-9,-9]')
 call row_case('integer(kind=8)','1 2 3'//nl,'[1_8,2_8,3_8]')
 call row_case('real','1.5 2.5 3.5'//nl,'[1.5,2.5,3.5]')
 call row_case('real(kind=8)','1.5 2.5 3.5'//nl,'[1.5_8,2.5_8,3.5_8]')
 call row_case('integer','1'//nl//'2 3'//nl,'[1,2,3]')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'if(st/=1.or.any(a(2,:)/=-9))error stop 1'//nl//'end program')
 call bind('1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==9,'conversion failure consumes record and preserves other row')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'if(st/=-1.or.any(a(2,:)/=-9))error stop 1'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'if(st/=1)error stop 2'//nl//'end program')
 call bind('1'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%endfile,'partial row EOF and past EOF statuses')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'print *,a(1,1)'//nl//'end program')
 call bind('1 bad 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'conversion failure undefines even transferred row prefix')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,0)'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'if(st/=0)error stop 1'//nl//'end program')
 call bind('unused'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%position==8,'zero columns retain empty-list record semantics')
 call compile('program p'//nl//'integer::u=27,st'//nl//'integer::a(2,0)'//nl// &
 'read(u,*,iostat=st)a(3,:)'//nl//'end program')
 call bind('unused'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'zero columns still check row bounds before input')
 call compile('program p'//nl//'integer,allocatable::a(:,:)'//nl//'integer::u=27,st,i'//nl// &
 'allocate(a(2,3))'//nl//'do i=1,2'//nl//'read(u,*,iostat=st)a(i,:)'//nl//'end do'//nl// &
 'if(any(a(1,:)/=[1,2,3]).or.any(a(2,:)/=[4,5,6]))error stop 1'//nl//'end program')
 call bind('1 2 3'//nl//'4 5 6'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'allocatable matrix rows receive Fortran ordered records')
 call compile('program p'//nl//'integer::a(4,3)'//nl//'a=-9'//nl//'call helper(a(1:4:2,:))'//nl// &
 'if(any(a(1,:)/=[1,2,3]).or.any(a(2,:)/=-9).or.any(a(3,:)/=-9).or.any(a(4,:)/=-9))error stop 1'//nl// &
 'contains'//nl//'subroutine helper(a)'//nl//'integer,intent(inout)::a(:,:)'//nl//'integer::u=27,st'//nl// &
 'read(u,*,iostat=st)a(1,:)'//nl//'end subroutine'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'assumed-shape strided actual copyback preserves unrelated rows')
 call compile('program p'//nl//'integer::i=1,st'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'call helper(a,i,st)'//nl//'if(st/=0.or.any(a(1,:)/=[1,2,3]))error stop 1'//nl//'contains'//nl// &
 'subroutine helper(a,i,st)'//nl//'integer,intent(inout)::a(:,:),i,st'//nl//'integer::u=27'//nl// &
 'read(u,*,iostat=st)a(i,:)'//nl//'end subroutine'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'distinct dummy index and IOSTAT storage accepted')
 call compile('program p'//nl//'integer::i=1'//nl//'integer::a(2,3)'//nl//'a=-9'//nl// &
 'call helper(a,i,i)'//nl//'contains'//nl// &
 'subroutine helper(a,i,st)'//nl//'integer,intent(inout)::a(:,:),i,st'//nl//'integer::u=27'//nl// &
 'read(u,*,iostat=st)a(i,:)'//nl//'end subroutine'//nl//'end program')
 call bind('1 2 3'//nl);call execute_program(p,d,input_units=inputs)
 call check(d%code/=0.and.inputs(1)%position==1,'same-actual dummy index/IOSTAT alias rejected before input')
 call bind('1 2 3'//nl);d=diagnostic_t();call execute_program(base,d,input_units=inputs,max_steps=1_int64)
 call check(d%code/=0.and.inputs(1)%position==1,'preflight budget cannot consume record')
 d=diagnostic_t();call execute_program(base,d);call check(d%code/=0,'unbound input never reads host')
 print *, 'PASS: list row READ runtime checks:',checks
contains
 subroutine row_case(decl,text,wanted)
  character(*),intent(in)::decl,text,wanted
  call compile('program p'//nl//'integer::u=27,st'//nl//decl//'::a(2,3)'//nl//'a=-9'//nl// &
   'read(u,*,iostat=st)a(1,:)'//nl//'if(st/=0.or.any(a(1,:)/='//wanted//').or.any(a(2,:)/=-9))error stop 1'//nl//'end program')
  call bind(text);call execute_program(p,d,input_units=inputs);call check(d%code==0,'row token and kind semantics')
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
