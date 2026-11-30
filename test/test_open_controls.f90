! SPDX-License-Identifier: MIT
program test_open_controls
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:output_resource_t,io_registry_t,initialize_io_registry,get_output_resource,execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::d
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 character(:),allocatable::source,data,before
 logical::exists
 integer::checks=0,j,k,pc,target,root
 outputs(1)%name='out'
 call initialize_io_registry(registry,d,outputs=outputs)
 call expect(d%code==0,'registry initialized')
 call compile(fixture('trim(name)//"ut"','0','close(u)'//nl//'return'//nl//'00123 error stop 99'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'omitted ACTION REPLACE and TRIM concatenation success; IOSTAT zero verified')
 call get_output_resource(registry,'out',data,exists,d)
 call expect(d%code==0.and.exists.and.len(data)==0,'successful REPLACE creates empty output')
 healthy=p;pc=0
 do j=1,p%nc
  if(p%code(j)%err_expr/=0)pc=j
 enddo
 call expect(pc>0,'ERR OPEN found')
 target=p%code(pc)%err_target;root=p%code(pc)%err_expr
 call expect(p%code(target)%statement_label==123,'leading-zero label resolved')
 do k=1,14
  bad=p
  select case(k)
  case(1);bad%code(pc)%err_expr=bad%ne+1
  case(2);bad%code(pc)%err_expr=0
  case(3);bad%code(pc)%err_target=0
  case(4);bad%code(pc)%err_target=bad%nc+1
  case(5);bad%code(pc)%err_target=pc
  case(6);bad%code(target)%statement_label=124
  case(7);bad%code(pc+1)%statement_label=123
  case(8);bad%code(pc+1)%statement_label=124
  case(9);bad%code(target)%scope=0
  case(10);bad%code(pc+1)%err_expr=root
  case(11);bad%expressions(root)%value%i=0_int64
  case(12);bad%expressions(root)%value%i=100000_int64
  case(13);bad%expressions(root)%scope=0
  case(14);bad%code(pc+1)%op=op_branch
  end select
  call expect(.not.valid_open_error_metadata(bad),'malformed ERR graph rejected by public guard')
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call expect(d%code/=0,'malformed ERR graph rejected by adapter')
  d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
  call expect(d%code/=0,'malformed ERR graph rejected at runtime')
 enddo
 ! Valid IR value with source coordinates stolen from another expression.
 bad=p;bad%expressions(root)%line=bad%expressions(p%code(pc)%a)%line
 bad%expressions(root)%column=bad%expressions(p%code(pc)%a)%column
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'ERR literal source occurrence substitution rejected')
 bad=p;bad%code(target)%column=bad%code(target)%column+1
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'target statement source occurrence substitution rejected')
 call compile(fixture('"missing"','504','error stop 88'//nl//'123 return'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'operational failure stores IOSTAT before labeled RETURN')
 call compile(fixture('"out"','505','error stop 88'//nl//'123 return'))
 ! Set up prior bytes and a live connection. Failed REPLACE must preserve both.
 call seed_output()
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'busy replacement handled by ERR')
 call get_output_resource(registry,'out',data,exists,d)
 call expect(d%code==0.and.exists.and.data=='7'//nl,'failed replacement preserves existing bytes')
 call connection_probe()
 call compile('program p'//nl//'close(20)'//nl//'end program')
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'close prior connection after failed replacement')
 call compile(fixture('name','0','return'//nl//'123 return',undefined=.true.))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code/=0,'undefined FILE evaluation remains fatal despite ERR')
 call reject('program p'//nl//'integer::u'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",err=123)'//nl//'end program','missing target')
 call reject('program p'//nl//'integer::u'//nl//'123 print *,1'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",err=123)'//nl//'end program','backward target')
 call reject('program p'//nl//'123 print *,1'//nl//'end program','unused label')
 call reject('program p'//nl//'integer::u'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",err=123)'//nl//'123 print *,1'//nl// &
  '123 print *,2'//nl//'end program','duplicate label')
 call reject('program p'//nl//'integer::u'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",err=123)'//nl//'if(u>0)then'//nl// &
  '123 print *,1'//nl//'end if'//nl//'end program','structured owner')
 call reject('program p'//nl//'integer::u'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",err=123)'//nl//'contains'//nl// &
  'subroutine q()'//nl//'123 return'//nl//'end subroutine'//nl//'end program','cross-scope label')
 call compile(fixture('"missing"','504','error stop 88'//nl//'123 stop'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==3.and.d%stop_status==0,'ERR target plain STOP preserves successful-stop semantics')
 d=diagnostic_t();call execute_program(healthy,d,io_registry=registry,max_steps=1_int64)
 call expect(d%code==2,'work-budget failure remains fatal despite ERR')
 call expect(index(d%message,'step limit')>0,'budget failure diagnostic is not handled OPEN status')
 d=diagnostic_t();call execute_program(healthy,d,io_registry=registry)
 call expect(d%code==0,'healthy retry after errors')
 print *, 'PASS: OPEN controls native checks:',checks
contains
 function fixture(file,expected,tail,undefined)result(text)
 character(*),intent(in)::file,expected,tail
 logical,intent(in),optional::undefined
 character(:),allocatable::text,init
 init='name="o"'//nl
 if(present(undefined))then
  if(undefined)init=''
 endif
 text='program p'//nl//'integer::s'//nl//'call attempt(s)'//nl// &
  'if(s/='//expected//')error stop 70'//nl//'contains'//nl//'subroutine attempt(s)'//nl// &
  'integer,intent(out)::s'//nl//'integer::u'//nl//'character(8)::name'//nl// &
  'u=20'//nl//init//'open(u,file='//file//',status="replace",err=00123,iostat=s)'//nl// &
  tail//nl//'end subroutine'//nl//'end program'
 end function
 subroutine connection_probe()
 type(program_t)::probe
 d=diagnostic_t()
 call parse_subset('program p'//nl//'integer::u'//nl//'logical::opened'//nl//'u=20'//nl// &
  'inquire(unit=u,opened=opened)'//nl//'if(.not.opened)error stop 91'//nl//'end program',probe,d)
 call expect(d%code==0,'connection probe parses')
 call execute_program(probe,d,io_registry=registry)
 call expect(d%code==0,'failed replacement preserves prior connection')
 end subroutine
 subroutine seed_output()
 type(program_t)::seed
 d=diagnostic_t()
 call parse_subset('program p'//nl//'integer::u'//nl//'u=20'//nl// &
  'open(u,file="out",action="write",status="replace")'//nl// &
  'write(u,"(i0)")7'//nl//'end program',seed,d)
 call expect(d%code==0,'seed source parses')
 call execute_program(seed,d,io_registry=registry)
 call expect(d%code==0,'seed output bytes and live connection')
 end subroutine
 subroutine compile(text)
 character(*),intent(in)::text
 source=text;d=diagnostic_t();call parse_subset(source,p,d)
 call expect(d%code==0,'OPEN fixture parses')
 call verify_frontend(source,p,d)
 call expect(d%code==0,'OPEN fixture source binds')
 end subroutine
 subroutine reject(text,label)
 character(*),intent(in)::text,label
 d=diagnostic_t();call parse_subset(text,bad,d)
 call expect(d%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *, 'FAILED: ',label,' mutation=',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
