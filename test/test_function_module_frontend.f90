! SPDX-License-Identifier: MIT
program test_function_module_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='module m'//nl//'integer::table(4)=0,other(4)=0'//nl//'contains'//nl// &
 'recursive function memo(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer::r'//nl// &
 'if(n<=1)then'//nl//'r=1'//nl//'else'//nl//'r=memo(n-1)+1'//nl//'endif'//nl// &
 'table(n)=r'//nl//'end function'//nl// &
 'function helper(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer::r'//nl//'table(n)=9'//nl//'r=table(n)'//nl//'end function'//nl// &
 'function via_helper(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer::r'//nl// &
 'r=helper(n)'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x'//nl//'x=memo(4)'//nl// &
 'if(x/=4.or.any(table/=[1,2,3,4]))error stop 1'//nl//'table=0'//nl//'x=memo(3)'//nl// &
 'if(x/=3.or.any(table/=[1,2,3,0]))error stop 2'//nl//'x=via_helper(4)'//nl// &
 'if(x/=9.or.table(4)/=9)error stop 3'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::diag
 integer::checks=0,k,j,pc,owner,target,alt,rhs,index
 call parse_subset(source,p,diag);call expect(diag%code==0,'parse recursive module assignment')
 call verify_frontend(source,p,diag);call expect(diag%code==0,'independent module assignment binding')
 call execute_program(p,diag);call expect(diag%code==0,'shared module state recursion/helper and later calls')
 owner=0;target=0;alt=0;pc=0
 do j=1,p%np
  if(p%procedures(j)%name=='memo')owner=j
 enddo
 do j=1,p%ns
  if(p%symbols(j)%name=='table')target=j
  if(p%symbols(j)%name=='other')alt=j
 enddo
 do j=1,p%nc
  if(p%code(j)%op==op_assign.and.p%code(j)%scope==owner.and.p%code(j)%symbol==target)pc=j
 enddo
 call expect(pc>0.and.alt>0.and.owner>0,'module assignment located')
 rhs=p%code(pc)%a;index=p%code(pc)%b
 do k=1,12
  bad=p
  select case(k)
  case(1);bad%code(pc)%symbol=alt
  case(2);bad%code(pc)%scope=0
  case(3);bad%procedures(owner)%is_pure=.true.
  case(4);bad%procedures(owner)%is_simple=.true.
  case(5);bad%procedures(owner)%is_recursive=.false.
  case(6);bad%symbols(target)%is_parameter=.true.
  case(7);bad%symbols(target)%scope=owner
  case(8);bad%code(pc)%b=0
  case(9);bad%expressions(index)%symbol=target
  case(10);bad%expressions(rhs)%typ=ty_real
  case(11);bad%code(pc)%component=1
  case(12);bad%code(pc)%c=index
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'module assignment metadata/source mutation rejects')
 enddo
 diag=diagnostic_t();call verify_frontend(source,p,diag)
 call expect(diag%code==0,'healthy binding retry')
 call execute_program(p,diag);call expect(diag%code==0,'healthy fresh execution retry')
 print *,'PASS: function module frontend checks:',checks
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
