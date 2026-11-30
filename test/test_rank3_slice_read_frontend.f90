! SPDX-License-Identifier: MIT
program test_rank3_slice_read_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,i,j,s'//nl// &
 'integer::a(2,2,3)'//nl//'character(4)::c(2)'//nl//'u=20'//nl//'i=1'//nl//'j=2'//nl//'a=-9'//nl// &
 'open(u,file="input",action="read",status="old")'//nl// &
 'read(u,*,iostat=s)c,a(i+0,j+0,:)'//nl//'if(s/=0.or.any(a(1,2,:)/=[1,2,3]).or.any(a(2,1,:)/=-9).or.any(c/=["one ","two " ]))error stop 1'//nl// &
 'read(u,*,iostat=s)c,a(2,1,:)'//nl//'if(s/=0.or.any(a(2,1,:)/=[4,5,6]).or.any(c/=["four","five"]))error stop 2'//nl//'close(u)'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,j,k,pc,pc2,item,item2,idx,left,right,prefix1,prefix2,idx2,left2,right2
 inputs(1)%name='input';inputs(1)%data='one two 1 2 3'//nl//'four five 4 5 6'//nl
 call compile(source)
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'strided row transfer and untouched neighboring row')
 healthy=p;pc=0;pc2=0
 do j=1,p%nc
  if(p%code(j)%op/=op_read_external)cycle
  if(pc==0)then
   pc=j
  else
   pc2=j
  endif
 enddo
 call expect(min(pc,pc2)>0,'two independent READ occurrences')
 prefix1=p%code(pc)%items(1);prefix2=p%code(pc2)%items(1)
 item=p%code(pc)%items(2);item2=p%code(pc2)%items(2)
 idx=p%expressions(item)%left
 left=p%expressions(idx)%left;right=p%expressions(idx)%right
 idx2=p%expressions(item)%left2;left2=p%expressions(idx2)%left;right2=p%expressions(idx2)%right
 do k=1,40
  bad=p
  select case(k)
  case(1);bad%code(pc)%items(2)=item2
  case(2);bad%expressions(item)%left=bad%expressions(item2)%left
  case(3);bad%expressions(item)%column=bad%expressions(idx)%column
  case(4);bad%expressions(item)%line=bad%expressions(item2)%line
  case(5);bad%expressions(idx)%column=bad%expressions(left)%column
  case(6);bad%expressions(left)%column=bad%expressions(right)%column
  case(7);bad%expressions(right)%line=bad%expressions(item2)%line
  case(8);bad%expressions(item)%scope=1
  case(9);bad%expressions(item)%rank=0
  case(10);bad%expressions(item)%typ=ty_character
  case(11);bad%expressions(item)%triplet=[.true.,.false.,.false.]
  case(12);bad%expressions(item)%right=right
  case(13);bad%expressions(item)%parenthesized=.true.
  case(14);bad%code(pc)%items=[item,item2]
  case(15);bad%code(pc)%format='(a)'
  case(16);bad%code(pc)%format_expr=item
  case(17);bad%code(pc)%b=bad%code(pc)%a
  case(18);bad%code(pc)%a=idx
  case(19);bad%expressions(idx)%left=bad%code(pc)%b
  case(20);bad%expressions(idx)%op='-'
  case(21);bad%expressions(right)%value%i=1
  case(22);bad%code(pc)%err_expr=right
  case(23);bad%code(pc)%statement_label=10
  case(24);bad%code(pc)%symbol=bad%expressions(item)%symbol
  case(25);bad%code(pc)%items=[item,prefix1]
  case(26);bad%code(pc)%items(1)=prefix2
  case(27);bad%expressions(prefix1)%line=bad%expressions(prefix2)%line
  case(28);bad%expressions(prefix1)%column=bad%expressions(item)%column
  case(29);bad%expressions(prefix1)%rank=0
  case(30);bad%expressions(prefix1)%typ=ty_integer
  case(31);bad%expressions(prefix1)%character_len=3
  case(32);bad%code(pc)%items=[prefix1,prefix1,item]
  case(33);bad%expressions(item)%left2=idx
  case(34);bad%expressions(idx2)%column=bad%expressions(idx)%column
  case(35);bad%expressions(left2)%column=bad%expressions(left)%column
  case(36);bad%expressions(right2)%line=bad%expressions(item2)%line
  case(37);bad%expressions(item)%left3=right2
  case(38);bad%expressions(item)%triplet=[.false.,.true.,.false.]
  case(39);bad%expressions(idx2)%left=bad%code(pc)%b
  case(40);bad%expressions(item)%left2=0
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'mixed row READ source/schema mutation rejects')
 enddo
 call compile('program p'//nl//'integer::u,s'//nl//'real(8),allocatable::a(:,:,:)'//nl// &
 'character(4)::c(2)'//nl//'allocate(a(2,2,3))'//nl//'a=-9'//nl//'u=20'//nl//'open(u,file="input",action="read",status="old")'//nl// &
 'call f(u,c,a)'//nl//'if(any(a(1,1,:)/=[1d0,2d0,3d0]).or.any(a(2,1,:)/=[4d0,5d0,6d0]))error stop 1'//nl//'close(u)'//nl// &
 'contains'//nl//'subroutine f(u,c,a)'//nl//'integer,intent(in)::u'//nl// &
 'character(*),intent(out)::c(:)'//nl//'real(8),intent(out)::a(:,:,:)'//nl//'integer::i,s'//nl// &
 'do i=1,2'//nl//'read(u,*,iostat=s)c,a(i,1,:)'//nl// &
 'if(s/=0)error stop 2'//nl//'end do'//nl//'end subroutine'//nl//'end program')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'assumed-shape numeric dummy rows')
 diag=diagnostic_t();call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(healthy,diag,io_registry=registry);call expect(diag%code==0,'healthy retry')
 print *,'PASS: rank3 slice READ frontend checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,p,diag)
 call expect(diag%code==0,'parse fixture')
 call verify_frontend(text,p,diag);call expect(diag%code==0,'bind fixture')
 end subroutine
 subroutine reject_source(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,bad,diag);call expect(diag%code/=0,'unsupported source rejects')
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED: ',label,' mutation=',k,' line=',diag%line,' column=',diag%column
 if(allocated(diag%message))print *,diag%message
 error stop 1
 end subroutine
end program
