! SPDX-License-Identifier: MIT
program test_list_numeric_element_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,i,s'//nl// &
 'integer::a(2)'//nl//'u=20'//nl//'i=1'//nl//'a=-9'//nl// &
 'open(u,file="input",action="read",status="old")'//nl// &
 'read(u,*,iostat=s)a(i+0)'//nl//'if(s/=0.or.a(1)/=11.or.a(2)/=-9)error stop 1'//nl// &
 'read(u,*,iostat=s)a(2)'//nl//'if(s/=0.or.a(2)/=22)error stop 2'//nl//'close(u)'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,j,k,pc,pc2,item,item2,idx,left,right
 character(:),allocatable::unary_source
 inputs(1)%name='input';inputs(1)%data='11'//nl//'22'//nl
 call compile(source)
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'list element executes and other element preserved')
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
 item=p%code(pc)%items(1);item2=p%code(pc2)%items(1)
 idx=p%expressions(item)%left
 left=p%expressions(idx)%left;right=p%expressions(idx)%right
 do k=1,24
  bad=p
  select case(k)
  case(1);bad%code(pc)%items(1)=item2
  case(2);bad%expressions(item)%left=bad%expressions(item2)%left
  case(3);bad%expressions(item)%column=bad%expressions(idx)%column
  case(4);bad%expressions(item)%line=bad%expressions(item2)%line
  case(5);bad%expressions(idx)%column=bad%expressions(left)%column
  case(6);bad%expressions(left)%column=bad%expressions(right)%column
  case(7);bad%expressions(right)%line=bad%expressions(item2)%line
  case(8);bad%expressions(item)%scope=1
  case(9);bad%expressions(item)%rank=1
  case(10);bad%expressions(item)%typ=ty_logical
  case(11);bad%expressions(item)%character_len=3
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
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'list element source/schema mutation rejects')
 enddo
 call compile('program p'//nl//'integer::u,s'//nl//'real,allocatable::a(:)'//nl// &
 'u=20'//nl//'open(u,file="input",action="read",status="old")'//nl//'call f(u,a)'//nl// &
 'if(a(1)/=11.or.a(2)/=22)error stop 1'//nl//'close(u)'//nl// &
 'contains'//nl//'subroutine f(u,a)'//nl//'integer,intent(in)::u'//nl// &
 'real,allocatable,intent(out)::a(:)'//nl//'integer::i,s'//nl// &
 'allocate(a(2))'//nl//'do i=1,2'//nl//'read(u,*,iostat=s)a(i)'//nl// &
 'if(s/=0)error stop 2'//nl//'end do'//nl//'end subroutine'//nl//'end program')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'numeric allocatable dummy element')
 unary_source='program p'//nl//'integer::u,i,s'//nl//'real(8)::a(2,2)'//nl// &
 'u=20'//nl//'i=-1'//nl//'a=-9'//nl// &
 'open(u,file="input",action="read",status="old")'//nl// &
 'read(u,*,iostat=s)a(-i,2)'//nl// &
 'if(s/=0.or.a(1,2)/=11.or.a(2,2)/=-9)error stop 1'//nl//'close(u)'//nl//'end program'
 call compile(unary_source)
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'rank-two real8 unary-index element')
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 item=p%code(pc)%items(1);idx=p%expressions(item)%left
 bad=p;bad%expressions(idx)%column=bad%expressions(bad%expressions(idx)%left)%column
 call verify_frontend(unary_source,bad,diag)
 call expect(diag%code/=0,'unary index physical occurrence mismatch')
 bad=p;bad%expressions(item)%right=bad%expressions(item)%left
 diag=diagnostic_t();call verify_frontend(unary_source,bad,diag)
 call expect(diag%code/=0,'second subscript occurrence substitution')
 diag=diagnostic_t();call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(healthy,diag,io_registry=registry);call expect(diag%code==0,'healthy retry')
 print *,'PASS: list numeric element frontend checks:',checks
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
