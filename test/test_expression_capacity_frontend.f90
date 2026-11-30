! SPDX-License-Identifier: MIT
program test_expression_capacity_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::statement='x=((1+2)+(3+4))+((5+6)+(7+8))+((9+10)+(11+12))+((13+14)+(15+16))'
 character(:),allocatable::source
 type(program_t)::p,bad
 type(diagnostic_t)::diag
 integer::checks=0,k,j,pc,root,leaf
 source='program p'//nl//'integer::x'//nl//repeat(statement//nl,700)// &
 'if(x/=136)error stop 1'//nl//'end program'
 call parse_subset(source,p,diag);call expect(diag%code==0,'parse shallow source beyond old cap')
 call expect(p%ne>20000.and.p%ne<=max_expressions,'high expression IDs admitted within bound')
 call verify_frontend(source,p,diag);call expect(diag%code==0,'independent high-ID source binding')
 call execute_program(p,diag);call expect(diag%code==0,'high-ID execution')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_assign)pc=j
 enddo
 root=p%code(pc)%a;leaf=0
 do j=20001,p%ne
  if(p%expressions(j)%kind==ex_literal.and.p%expressions(j)%typ==ty_integer)leaf=j
 enddo
 call expect(root>20000.and.leaf>20000,'late statement and literal found')
 do k=1,12
  bad=p
  select case(k)
  case(1);bad%ne=max_expressions+1
  case(2);bad%ne=-1
  case(3);bad%code(pc)%a=max_expressions+1
  case(4);bad%expressions(root)%left=max_expressions+1
  case(5);bad%expressions(root)%right=root
  case(6);bad%expressions(leaf)%value%i=999
  case(7);bad%expressions(root)%scope=1
  case(8);bad%expressions(root)%op='-'
  case(9)
   deallocate(bad%expressions);allocate(bad%expressions(0:max_expressions-1))
   bad%expressions(0:p%ne-1)=p%expressions(:p%ne)
  case(10)
   deallocate(bad%expressions);allocate(bad%expressions(max_expressions+1))
  case(11)
   deallocate(bad%expressions)
  case(12)
   deallocate(bad%expressions);allocate(bad%expressions(p%ne-1))
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'malformed high-ID metadata or source binding rejects')
 enddo
 diag=diagnostic_t();call verify_frontend(source,p,diag)
 call expect(diag%code==0,'healthy verification after hostile high-ID input')
 print *,'PASS: expression capacity frontend checks:',checks
contains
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
