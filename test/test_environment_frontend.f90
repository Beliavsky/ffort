! SPDX-License-Identifier: MIT
program test_environment_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'character(20)::key,value,other'//nl// &
 'integer::n,status,n2'//nl//'logical::t'//nl//'key="NO_SUCH"'//nl//'t=.true.'//nl// &
 'call get_environment_variable(trim(key)//"X",value,n,status,t)'//nl// &
 'call get_environment_variable(name=key,length=n2,trim_name=t)'//nl//'end program'
 character(*),parameter::paren_source='program p'//nl//'logical::t'//nl//'t=.true.'//nl// &
 'call get_environment_variable("X",trim_name=(t))'//nl//'end program'
 character(*),parameter::bare_source='program p'//nl//'logical::t'//nl//'t=.true.'//nl// &
 'call get_environment_variable("X",trim_name=t)'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 integer::checks=0,j,k,pc,pc2,e,e2,root,left,right
 call compile(source)
 call execute_program(p,diag);call expect(diag%code==0,'empty-map inquiry executes')
 healthy=p;pc=0;pc2=0
 do j=1,p%nc
  if(p%code(j)%op/=op_environment_query)cycle
  if(pc==0)then
   pc=j
  else
   pc2=j
  endif
 enddo
 call expect(min(pc,pc2)>0,'distinct inquiries located')
 e=p%code(pc)%items(3);e2=p%code(pc2)%items(3)
 root=p%code(pc)%items(1);left=p%expressions(root)%left;right=p%expressions(root)%right
 do k=1,24
  bad=p
  select case(k)
  case(1);bad%code(pc)%items(1)=0
  case(2);bad%code(pc)%items(3)=0
  case(3);bad%code(pc)%items(3)=e2
  case(4);bad%expressions(e)%symbol=p%expressions(e2)%symbol
  case(5);bad%expressions(e)%line=p%expressions(e2)%line
  case(6);bad%expressions(e)%column=bad%expressions(e)%column+1
  case(7);bad%code(pc)%column=bad%code(pc)%column+1
  case(8);bad%code(pc)%line=bad%code(pc2)%line
  case(9);bad%code(pc)%d=1
  case(10);bad%code(pc)%statement_label=12
  case(11);bad%code(pc)%err_expr=e
  case(12);bad%code(pc)%items=[e]
  case(13);deallocate(bad%code(pc)%items)
  case(14);bad%expressions(e)%parenthesized=.true.
  case(15);bad%expressions(e)%scope=1
  case(16);bad%expressions(e)%real_kind=8
  case(17);bad%expressions(e)%left=e
  case(18);bad%code(pc)%items(4)=e
  case(19);bad%symbols(bad%expressions(e)%symbol)%is_parameter=.true.
  case(20);bad%expressions(root)%column=bad%expressions(left)%column
  case(21);bad%expressions(left)%column=bad%expressions(right)%column
  case(22);bad%expressions(right)%line=bad%expressions(e2)%line
  case(23);bad%code(pc)%items(1)=bad%code(pc2)%items(1)
  case(24);bad%code(pc)%items(5)=0
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'environment metadata/source mutation rejects')
 enddo
 call compile(paren_source)
 do j=1,p%nc
  if(p%code(j)%op==op_environment_query)pc=j
 enddo
 root=p%code(pc)%items(5);bad=p;bad%expressions(root)%parenthesized=.false.
 diag=diagnostic_t();call verify_frontend(paren_source,bad,diag)
 call expect(diag%code/=0,'parenthesized TRIM_NAME cannot become absent optional')
 call compile(bare_source)
 do j=1,p%nc
  if(p%code(j)%op==op_environment_query)pc=j
 enddo
 root=p%code(pc)%items(5);bad=p;bad%expressions(root)%parenthesized=.true.
 diag=diagnostic_t();call verify_frontend(bare_source,bad,diag)
 call expect(diag%code/=0,'bare TRIM_NAME cannot become expression')
 call compile('program p'//nl//'integer::s,n'//nl//'character(20)::v'//nl// &
 'call get_environment_variable("PATH",value=v,length=n,status=s)'//nl// &
 'if(s/=1.or.n/=0.or.v/=" ")error stop 1'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'no inherited PATH binding')
 call compile('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(v,n,s,t)'//nl// &
 'character(20),optional,intent(out)::v'//nl//'integer,optional,intent(out)::n,s'//nl// &
 'logical,optional,intent(in)::t'//nl// &
 'call get_environment_variable("X",v,n,s,t)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'absent optionals forwarded')
 call compile('program p'//nl//'character(20)::key'//nl//'integer::s'//nl//'key="PATH"'//nl// &
 'call get_environment_variable(key,key,status=s)'//nl//'if(s/=1.or.key/=" ")error stop 1'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'NAME VALUE alias uses staged input')
 call compile('program p'//nl//'integer::n'//nl//'call get_environment_variable( &'//nl// &
 ' name="X",length=n)'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'continued keyword inquiry')
 call compile('program p'//nl//'integer::x'//nl//'call get_environment_variable(x)'//nl// &
 'if(x/=17)error stop 1'//nl//'contains'//nl//'subroutine get_environment_variable(x)'//nl// &
 'integer,intent(out)::x'//nl//'x=17'//nl//'end subroutine'//nl//'end program')
 call expect(all(p%code(:p%nc)%op/=op_environment_query),'user shadow retains CALL')
 call execute_program(p,diag);call expect(diag%code==0,'user shadow executes')
 call reject_source('program p'//nl//'call get_environment_variable()'//nl//'end program')
 call reject_source('program p'//nl//'integer::n'//nl// &
 'call get_environment_variable("X",length=(n))'//nl//'end program')
 call reject_source('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
 'call get_environment_variable("X")'//nl//'end subroutine'//nl//'end program')
 diag=diagnostic_t();call execute_program(healthy,diag);call expect(diag%code==0,'healthy retry')
 print *,'PASS: environment frontend checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,p,diag)
 call expect(diag%code==0,'parse fixture')
 call verify_frontend(text,p,diag);call expect(diag%code==0,'bind fixture')
 end subroutine
 subroutine reject_source(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,bad,diag);call expect(diag%code/=0,'invalid source rejects')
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
