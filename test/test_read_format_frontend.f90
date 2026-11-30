! SPDX-License-Identifier: MIT
program test_read_format_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,i,s'//nl// &
 'character(4)::a(2),fmt,other'//nl//'u=20'//nl//'i=1'//nl//'fmt="(a)"'//nl//'other="(a)"'//nl// &
 'a="old"'//nl//'open(u,file="input",action="read",status="old")'//nl// &
 'read(u,fmt,iostat=s)a(i+0)'//nl//'if(s/=0.or.a(1)/="one")error stop 1'//nl// &
 'read(u,other,iostat=s)a(2)'//nl//'if(s/=0.or.a(2)/="two")error stop 2'//nl// &
 'close(u)'//nl//'end program'
 character(*),parameter::internal_source='program p'//nl//'character(4)::text'//nl// &
 'integer::x'//nl//'text="1"'//nl//'read(text,*)x'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,j,k,pc,pc2,f,f2,item,idx,left,right
 inputs(1)%name='input';inputs(1)%data='one'//nl//'two'//nl
 call compile(source)
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry);call expect(diag%code==0,'dynamic format element input executes')
 healthy=p;pc=0;pc2=0
 do j=1,p%nc
  if(p%code(j)%op/=op_read_external)cycle
  if(pc==0)then
   pc=j
  else
   pc2=j
  endif
 enddo
 call expect(min(pc,pc2)>0,'separate input statements located')
 f=p%code(pc)%format_expr;f2=p%code(pc2)%format_expr
 item=p%code(pc)%items(1);idx=p%expressions(item)%left
 left=p%expressions(idx)%left;right=p%expressions(idx)%right
 do k=1,20
  bad=p
  select case(k)
  case(1);bad%code(pc)%format_expr=0
  case(2);bad%code(pc)%format_expr=f2
  case(3);bad%expressions(f)%symbol=bad%expressions(f2)%symbol
  case(4);bad%expressions(f)%line=bad%expressions(f2)%line
  case(5);bad%expressions(f)%column=bad%expressions(f)%column+1
  case(6);bad%expressions(f)%parenthesized=.true.
  case(7);bad%expressions(f)%scope=1
  case(8);bad%expressions(f)%rank=1
  case(9);bad%expressions(f)%typ=ty_integer
  case(10);bad%code(pc)%format='(a)'
  case(11);bad%expressions(item)%column=bad%expressions(f)%column
  case(12);bad%expressions(idx)%column=bad%expressions(left)%column
  case(13);bad%expressions(left)%column=bad%expressions(right)%column
  case(14);bad%expressions(right)%line=bad%expressions(f2)%line
  case(15);bad%expressions(item)%left=bad%expressions(bad%code(pc2)%items(1))%left
  case(16);bad%code(pc)%items(1)=bad%code(pc2)%items(1)
  case(17);bad%expressions(f)%left=f
  case(18);bad%expressions(f)%value%i=1
  case(19);bad%expressions(item)%scope=1
  case(20);bad%expressions(f)%character_len=3
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'READ format/item source mutation rejects')
 enddo
 call compile('program p'//nl//'integer::u,s'//nl//'character(4)::a(2)'//nl// &
 'u=20'//nl//'open(u,file="input",action="read",status="old")'//nl//'call f(u,a,"(a)")'//nl//'close(u)'//nl// &
 'contains'//nl//'subroutine f(u,a,fmt)'//nl//'integer,intent(in)::u'//nl// &
 'character(*),intent(out)::a(:)'//nl//'character(*),optional,intent(in)::fmt'//nl//'integer::s'//nl// &
 'if(present(fmt))then'//nl//'read(u,fmt,iostat=s)a(1)'//nl//'endif'//nl// &
 'if(s/=0.or.a(1)/="one")error stop 1'//nl//'end subroutine'//nl//'end program')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry);call expect(diag%code==0,'assumed-length optional format and array dummy')
 call compile(internal_source)
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 bad=p;bad%code(pc)%format_expr=bad%code(pc)%a
 diag=diagnostic_t();call verify_frontend(internal_source,bad,diag)
 call expect(diag%code/=0,'internal READ cannot acquire dynamic FMT metadata')
 call reject_source('program p'//nl//'integer::u'//nl//'character(4)::f,a'//nl// &
 'read(u,(f))a'//nl//'end program')
 call reject_source('program p'//nl//'integer::u'//nl//'character(4)::f,a'//nl// &
 'read(u,trim(f))a'//nl//'end program')
 call reject_source('program p'//nl//'integer::u'//nl//'character(4)::f,a'//nl// &
 'read(u+0,f)a'//nl//'end program')
 diag=diagnostic_t();call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(healthy,diag,io_registry=registry);call expect(diag%code==0,'healthy retry')
 print *,'PASS: READ format frontend checks:',checks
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
