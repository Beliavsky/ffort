! SPDX-License-Identifier: MIT
program test_host_array_write_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a'),source='module m'//nl//'contains'//nl// &
 'integer function f()result(r)'//nl//'integer::a(2)'//nl//'a=1'//nl// &
 'call host(a)'//nl//'r=sum(a)'//nl//'end function'//nl// &
 'subroutine host(a)'//nl//'integer,intent(inout)::a(:)'//nl//'call child(2)'//nl//'contains'//nl// &
 'recursive subroutine child(k)'//nl//'integer,intent(in)::k'//nl// &
 'if(k>0)call child(k-1)'//nl//'a(1)=a(1)+1'//nl//'end subroutine'//nl// &
 'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'integer::r'//nl//'r=f()'//nl//'if(r/=5)error stop 1'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,k,j,root,host,child,pc,s,e
 call parse_subset(source,p,d);call check(d%code==0,'parse nested host write')
 call verify_frontend(source,p,d);call check(d%code==0,'bind exact source')
 call execute_program(p,d);call check(d%code==0,'recursive host activation')
 root=0;host=0;child=0;pc=0
 do j=1,p%np
  if(p%procedures(j)%name=='f')root=j
  if(p%procedures(j)%name=='host')host=j
  if(p%procedures(j)%name=='child')child=j
 enddo
 do j=1,p%nc
  if(p%code(j)%op==op_assign.and.p%code(j)%scope==child)pc=j
 enddo
 call check(min(root,host,child,pc)>0,'locate distinct roles')
 s=p%code(pc)%symbol;e=p%code(pc)%b
 call check(valid_host_array_assignment(p,p%code(pc),child),'shared narrow schema')
 do k=1,20
  bad=p
  select case(k)
  case(1);bad%procedures(root)%is_pure=.true.
  case(2);bad%procedures(root)%is_simple=.true.
  case(3);bad%procedures(root)%is_elemental=.true.
  case(4);bad%procedures(child)%is_pure=.true.
  case(5);bad%procedures(child)%parent_procedure=root
  case(6);bad%code(pc)%scope=host
  case(7);bad%symbols(s)%scope=root
  case(8);bad%symbols(s)%dummy_intent=1
  case(9);bad%symbols(s)%is_optional=.true.
  case(10);bad%symbols(s)%is_saved=.true.
  case(11);bad%symbols(s)%is_pointer=.true.
  case(12);bad%symbols(s)%is_allocatable=.true.
  case(13);bad%code(pc)%b=0
  case(14);bad%code(pc)%b=bad%code(pc)%a
  case(15);bad%code(pc)%symbol=bad%procedures(child)%args(1)
  case(16);bad%expressions(e)%value%i=2
  case(17);bad%expressions(e)%typ=ty_real
  case(18);bad%code(pc)%line=1
  case(19);bad%code(pc)%end_target=1
  case(20);bad%code(pc)%err_target=1
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call check(d%code/=0,'forged source or host permission rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d)
 call check(d%code==0,'healthy source retry')
 call execute_program(p,d);call check(d%code==0,'healthy execution retry')
 print *,'PASS: host array write frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'check',checks,'mutation',k,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
