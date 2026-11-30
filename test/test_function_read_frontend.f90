! SPDX-License-Identifier: MIT
program test_function_read_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,x,a(3)'//nl// &
 'u=20'//nl//'open(u,file="input",action="read",status="old")'//nl// &
 'x=next_value(u)'//nl//'if(x/=11)error stop 1'//nl//'x=indirect(u)'//nl// &
 'if(x/=22)error stop 2'//nl//'a=next_value(u)'//nl//'if(any(a/=33))error stop 3'//nl// &
 'x=next_value(u)'//nl//'if(x/=44)error stop 4'//nl//'close(u)'//nl//'contains'//nl// &
 'function next_value(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r,s,other'//nl// &
 'read(u,*,iostat=s)r'//nl//'if(s/=0)error stop 5'//nl//'end function'//nl// &
 'function indirect(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r'//nl// &
 'r=next_value(u)'//nl//'end function'//nl//'end program'
 character(:),allocatable::legacy,bridge
 type(program_t)::p,bad
 type(diagnostic_t)::diag
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,k,j,pc,owner,item,alt
 inputs(1)%name='input';inputs(1)%data='11'//nl//'22'//nl//'33'//nl//'44'//nl
 call parse_subset(source,p,diag);call expect(diag%code==0,'parse ordinary function READ')
 call verify_frontend(source,p,diag);call expect(diag%code==0,'independent READ source binding')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'direct/indirect READ and exactly-once scalar broadcast')
 owner=0;alt=0;pc=0
 do j=1,p%np
  if(p%procedures(j)%name=='next_value')owner=j
 enddo
 do j=1,p%ns
  if(p%symbols(j)%name=='other'.and.p%symbols(j)%scope==owner)alt=j
 enddo
 do j=1,p%nc
  if(p%code(j)%op==op_read_external.and.p%code(j)%scope==owner)pc=j
 enddo
 call expect(pc>0.and.alt>0.and.owner>0,'function READ located')
 item=p%code(pc)%items(1)
 do k=1,12
  bad=p
  select case(k)
  case(1);bad%expressions(item)%symbol=alt
  case(2);bad%code(pc)%scope=0
  case(3);bad%procedures(owner)%is_pure=.true.
  case(4);bad%procedures(owner)%is_simple=.true.
  case(5);bad%procedures(owner)%is_elemental=.true.
  case(6);bad%code(pc)%a=item
  case(7);bad%code(pc)%b=item
  case(8);bad%expressions(item)%column=bad%expressions(p%code(pc)%a)%column
  case(9);bad%expressions(item)%rank=1
  case(10);bad%expressions(item)%typ=ty_real
  case(11);bad%code(pc)%format='(a)'
  case(12);bad%code(pc)%items=[item,item]
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'function READ metadata/source mutation rejects')
 enddo
 diag=diagnostic_t();call verify_frontend(source,p,diag)
 call expect(diag%code==0,'healthy binding retry')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'healthy fresh registry retry')
 legacy='program p'//nl//'integer::u,x'//nl//'u=20'//nl// &
 'open(u,file="input",action="read",status="old")'//nl//'x=legacy(u)'//nl// &
 'if(x/=11)error stop 1'//nl//'close(u)'//nl//'contains'//nl// &
 'impure elemental function legacy(u) result(r)'//nl//'integer,intent(in)::u'//nl// &
 'integer::r'//nl//'read(u,*)r'//nl//'end function'//nl//'end program'
 diag=diagnostic_t();call parse_subset(legacy,p,diag)
 call expect(diag%code==0,'legacy IMPURE ELEMENTAL READ parse')
 call verify_frontend(legacy,p,diag)
 call expect(diag%code==0,'legacy IMPURE ELEMENTAL READ binding')
 call initialize_io_registry(registry,diag,resources=inputs)
 call execute_program(p,diag,io_registry=registry)
 call expect(diag%code==0,'legacy IMPURE ELEMENTAL READ executes')
 bridge='program p'//nl//'contains'//nl// &
 'impure elemental function legacy(u) result(r)'//nl//'integer,intent(in)::u'//nl// &
 'integer::r'//nl//'r=reader(u)'//nl//'end function'//nl// &
 'function reader(u) result(r)'//nl//'integer,intent(in)::u'//nl// &
 'integer::r'//nl//'read(u,*)r'//nl//'end function'//nl//'end program'
 diag=diagnostic_t();call parse_subset(bridge,p,diag)
 call expect(diag%code/=0,'ordinary READ bridge below ELEMENTAL rejects')
 bridge='program p'//nl//'contains'//nl// &
 'function wrapper(u) result(r)'//nl//'integer,intent(in)::u'//nl// &
 'integer::r'//nl//'r=reader(u)'//nl//'end function'//nl// &
 'impure elemental function reader(u) result(r)'//nl//'integer,intent(in)::u'//nl// &
 'integer::r'//nl//'read(u,*)r'//nl//'end function'//nl//'end program'
 diag=diagnostic_t();call parse_subset(bridge,p,diag)
 call expect(diag%code/=0,'ELEMENTAL READ bridge below ordinary function rejects')
 print *,'PASS: function READ frontend checks:',checks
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
