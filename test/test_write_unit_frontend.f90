! SPDX-License-Identifier: MIT
program test_write_unit_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,output_resource_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,s'//nl//'u=20'//nl// &
 'open(20,file="out",action="write",status="replace")'//nl// &
 'write(unit=pick(19)+1,fmt="(i0)",iostat=s)7'//nl//'if(s/=0)error stop 1'//nl// &
 'write((u),"(i0)")8'//nl//'close(20)'//nl//'contains'//nl// &
 'integer function pick(x)'//nl//'integer,optional,intent(in)::x'//nl//'pick=19'//nl// &
 'if(present(x))pick=x'//nl//'end function'//nl//'integer function other(x)'//nl// &
 'integer,intent(in)::x'//nl//'other=x'//nl//'end function'//nl//'end program'
 character(*),parameter::optional_source='program p'//nl//'open(20,file="out",action="write",status="replace")'//nl// &
 'call f()'//nl//'close(20)'//nl//'contains'//nl//'subroutine f(u)'//nl// &
 'integer,optional,intent(in)::u'//nl//'write(choose(20,u),"(i0)")5'//nl//'end subroutine'//nl// &
 'integer function choose(d,u)'//nl//'integer,intent(in)::d'//nl//'integer,optional,intent(in)::u'//nl// &
 'choose=d'//nl//'if(present(u))choose=u'//nl//'end function'//nl//'end program'
 character(*),parameter::occurrence_prefix='program p'//nl//'integer::u,w'//nl// &
 'logical::csv'//nl//'character(3)::mode'//nl//'u=6'//nl//'w=6'//nl//'csv=.true.'//nl//'mode="yes"'//nl// &
 'if (csv) write (u,merge("(i0)","(i0)",csv),advance=mode) &'//nl// &
 '                '
 character(*),parameter::occurrence_source=occurrence_prefix//'w'//nl//'end program'
 character(*),parameter::same_name_source=occurrence_prefix//'u'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 type(io_registry_t)::registry
 type(output_resource_t)::outputs(1)
 character(:),allocatable::data
 logical::exists
 integer::checks=0,j,k,pc,pc2,root,left,right,proc
 outputs(1)%name='out'
 call compile(source)
 call initialize_io_registry(registry,diag,outputs=outputs)
 call execute_program(p,diag,io_registry=registry);call expect(diag%code==0,'function and parenthesized units execute')
 call get_output_resource(registry,'out',data,exists,diag)
 call expect(diag%code==0.and.exists.and.data=='7'//nl//'8'//nl,'virtual records match')
 healthy=p;pc=0;pc2=0
 do j=1,p%nc
  if(p%code(j)%op==op_write_external)pc=j
  if(p%code(j)%op==op_print.and.p%code(j)%a>0)pc2=j
 enddo
 call expect(min(pc,pc2)>0,'both WRITE routes located')
 root=p%code(pc)%a;left=p%expressions(root)%left;right=p%expressions(root)%right
 proc=0
 do j=1,p%np
  if(p%procedures(j)%name=='other')proc=j
 enddo
 do k=1,18
  bad=p
  select case(k)
  case(1);bad%code(pc)%a=0
  case(2);bad%code(pc)%symbol=bad%expressions(bad%code(pc2)%a)%symbol
  case(3);bad%code(pc)%a=bad%code(pc2)%a
  case(4);bad%expressions(root)%column=bad%expressions(left)%column
  case(5);bad%expressions(left)%column=bad%expressions(right)%column
  case(6);bad%expressions(right)%line=bad%code(pc2)%line
  case(7);bad%expressions(root)%scope=1
  case(8);bad%expressions(root)%rank=1
  case(9);bad%expressions(root)%typ=ty_character
  case(10);bad%expressions(left)%symbol=proc
  case(11);bad%expressions(left)%args=[right]
  case(12);bad%expressions(root)%left=root
  case(13);bad%expressions(bad%code(pc2)%a)%parenthesized=.false.
  case(14);bad%code(pc)%line=bad%code(pc2)%line
  case(15);bad%expressions(root)%real_kind=16
  case(16);bad%expressions(root)%value%i=1
  case(17);bad%expressions(root)%right=left
  case(18);bad%code(pc)%a=left
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'WRITE unit metadata/source mutation rejects')
 enddo
 call compile('program p'//nl//'character(16)::line'//nl//'write(line,"(i0)")9'//nl// &
 'if(trim(line)/="9")error stop 1'//nl//'end program')
 call expect(any(p%code(:p%nc)%op==op_write_internal),'CHAR unit remains internal')
 call execute_program(p,diag);call expect(diag%code==0,'internal CHAR unit executes')
 call compile('program p'//nl//'open(20,file="out",action="write",status="replace")'//nl// &
 'write(20,"(i0)")3'//nl//'write(abs(-20),"(i0)")4'//nl//'close(20)'//nl//'end program')
 call initialize_io_registry(registry,diag,outputs=outputs)
 call execute_program(p,diag,io_registry=registry);call expect(diag%code==0,'literal and intrinsic units execute')
 call compile(optional_source)
 call initialize_io_registry(registry,diag,outputs=outputs)
 call execute_program(p,diag,io_registry=registry);call expect(diag%code==0,'optional forwarding helper unit')
 do j=1,p%ne
  if(p%expressions(j)%kind/=ex_user_call)cycle
  if(size(p%expressions(j)%args)/=2)cycle
  root=p%expressions(j)%args(2)
  bad=p;bad%expressions(root)%parenthesized=.true.
  diag=diagnostic_t();call verify_frontend(optional_source,bad,diag)
  call expect(diag%code/=0,'optional helper argument source parentheses mutation rejects')
 enddo

 call reject_source('program p'//nl//'integer::u,x'//nl//'read(u+1,*)x'//nl//'end program')
 call reject_source('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
 'write(20+0,*)1'//nl//'end subroutine'//nl//'end program')
 diag=diagnostic_t();call initialize_io_registry(registry,diag,outputs=outputs)
 call execute_program(healthy,diag,io_registry=registry);call expect(diag%code==0,'healthy retry')
 call test_occurrence_mutations(occurrence_source,.false.)
 call test_occurrence_mutations(same_name_source,.true.)
 print *,'PASS: WRITE unit frontend checks:',checks
contains
 subroutine test_occurrence_mutations(text,same_name)
 character(*),intent(in)::text
 logical,intent(in)::same_name
 integer::instruction,unit_expr,item_expr,n
 call compile(text)
 instruction=0
 do n=1,p%nc
  if(p%code(n)%op/=op_write_external.and.p%code(n)%op/=op_print)cycle
  if(p%code(n)%a>0)instruction=n
 enddo
 call expect(instruction>0,'continued WRITE located')
 call expect(allocated(p%code(instruction)%items),'continued WRITE item list retained')
 unit_expr=p%code(instruction)%a
 item_expr=p%code(instruction)%items(1)
 call expect(p%expressions(unit_expr)%column==p%expressions(item_expr)%column,'different physical tokens share logical column')
 call expect(p%expressions(unit_expr)%line/=p%expressions(item_expr)%line,'unit and item occupy different physical lines')
 do k=1,5
  if(same_name.and.k==1)cycle ! same symbol, different physical position
  bad=p
  select case(k)
  case(1)
   bad%expressions(unit_expr)%symbol=p%expressions(item_expr)%symbol
  case(2)
   bad%expressions(unit_expr)%line=p%expressions(item_expr)%line
  case(3)
   bad%expressions(unit_expr)%column=p%expressions(unit_expr)%column+1
  case(4)
   bad%expressions(unit_expr)%symbol=p%expressions(item_expr)%symbol
   bad%expressions(unit_expr)%line=p%expressions(item_expr)%line
  case(5)
   bad%code(instruction)%a=item_expr
   bad%code(instruction)%symbol=p%expressions(item_expr)%symbol
  end select
  diag=diagnostic_t();call verify_frontend(text,bad,diag)
  call expect(diag%code/=0,'forged continued WRITE unit occurrence rejects')
 enddo
 end subroutine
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
 print *,'FAILED: ',label,' mutation=',k
 if(allocated(diag%message))print *,diag%message
 error stop 1
 end subroutine
end program
