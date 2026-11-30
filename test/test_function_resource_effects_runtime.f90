! SPDX-License-Identifier: MIT
program test_function_resource_effects_runtime
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t,output_resource_t,io_registry_t, &
 initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(value_t)::v,noargs(0)
 type(input_unit_t)::inputs(1)
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 character(:),allocatable::source,data,before
 logical::exists
 integer(int64)::budget
 integer::checks=0,j,k,f,outer,pc,mode
 do mode=1,3
 if(mode==1)then
 source='module m'//nl//'contains'//nl//'function effect() result(r)'//nl// &
 'integer::r,u'//nl//'logical::opened'//nl//'u=7'//nl// &
 'inquire(unit=u,opened=opened)'//nl//'inquire(file="source",number=r)'//nl// &
 'if(.not.opened)r=-99'//nl//'end function'//nl
 else if(mode==2)then
 source='module m'//nl//'contains'//nl//'function effect() result(r)'//nl// &
 'integer::r,u'//nl//'u=7'//nl//'write(u,"(a)",iostat=r) "record"'//nl//'end function'//nl
 else
 source='module m'//nl//'contains'//nl//'function effect() result(r)'//nl// &
 'integer::r,u'//nl//'u=7'//nl//'write(u,"(a)") "record"'//nl//'r=0'//nl//'end function'//nl
 endif
 source=source//'function outer() result(r)'//nl//'integer::r'//nl//'r=effect()'//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::x,u,a(2)'//nl//'u=7'//nl
 if(mode==1)then
 source=source//'open(u,file="source",action="read",status="old")'//nl// &
 'a=outer()'//nl//'if(any(a/=7))error stop 1'//nl
 else
 source=source//'open(u,file="sink",action="write",status="replace")'//nl// &
 'a=outer()'//nl//'if(any(a/=0))error stop 1'//nl
 endif
 source=source//'end program'
 call compile(source);base=p;f=0;outer=0;pc=0
 do j=1,p%np
 if(p%procedures(j)%name=='effect')f=j
 if(p%procedures(j)%name=='outer')outer=j
 enddo
 do j=1,p%nc
 if(p%code(j)%scope/=f)cycle
 if(p%code(j)%op==op_inquire_opened.or.p%code(j)%op==op_write_external.or.p%code(j)%op==op_print)pc=j
 enddo
 call reset()
 call execute_program(base,d,io_registry=registry)
 call check(d%code==0,'ordinary resource effect through nested call')
 if(mode/=1)then
 call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='record'//nl,'scalar broadcast writes once')
 endif
 do k=1,3
 q=base
 select case(k)
 case(1);q%procedures(outer)%is_pure=.true.
 case(2);q%procedures(outer)%is_simple=.true.
 case(3);q%procedures(outer)%is_elemental=.true.;q%procedures(outer)%has_impure_prefix=.true.
 end select
 d=diagnostic_t()
 call execute_program(q,d,procedure_index=outer,procedure_value=v,argument_values=noargs,io_registry=registry)
 call check(d%code/=0.and.(index(d%message,'forbidden below PURE, SIMPLE or ELEMENTAL')>0.or. &
 index(d%message,'impure function call inside a PURE procedure')>0.or. &
 index(d%message,'non-SIMPLE function call inside a SIMPLE procedure')>0),'ancestry guard')
 enddo
 q=base;q%procedures(f)%has_impure_prefix=.true.
 d=diagnostic_t()
 call execute_program(q,d,procedure_index=outer,procedure_value=v,argument_values=noargs, &
 io_registry=registry,io_in_progress=.true.)
 call check(d%code/=0.and.(index(d%message,'recursive I/O through an ordinary')>0.or. &
 d%message=='recursive virtual-file I/O is unsupported'),'ordinary to IMPURE busy guard')
 if(mode/=1)then
 d=diagnostic_t();call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.data=='record'//nl,'busy failure does not append')
 endif
 d=diagnostic_t();call execute_program(q,d,procedure_index=outer,procedure_value=v, &
 argument_values=noargs,io_registry=registry)
 call check(d%code==0,'ordinary to IMPURE permitted outside busy context')
 if(mode/=1)then
 d=diagnostic_t();call get_output_resource(registry,'sink',before,exists,d)
 call check(d%code==0.and.exists,'capture resource before budget failure')
 d=diagnostic_t();budget=0_int64
 call execute_program(base,d,procedure_index=outer,procedure_value=v,argument_values=noargs, &
 io_registry=registry,budget_remaining=budget)
 call check(d%code/=0,'exhausted budget blocks transfer')
 d=diagnostic_t();call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.data==before,'budget failure preserves resource bytes')
 d=diagnostic_t();budget=100000_int64
 call execute_program(base,d,procedure_index=outer,procedure_value=v,argument_values=noargs, &
 io_registry=registry,budget_remaining=budget)
 call check(d%code==0,'fresh budget retry succeeds')
 endif
 q=base;q%code(pc)%a=q%ne+1
 d=diagnostic_t();call execute_program(q,d,procedure_index=outer,procedure_value=v, &
 argument_values=noargs,io_registry=registry)
 call check(d%code/=0,'malformed resource input rejected')
 if(mode/=1)then
 d=diagnostic_t();call initialize_io_registry(registry,d)
 call check(d%code==0,'empty capability registry')
 call execute_program(base,d,procedure_index=outer,procedure_value=v,argument_values=noargs,io_registry=registry)
 if(mode==2)then
 call check(d%code==0.and.v%i/=0,'missing WRITE capability reported by IOSTAT')
 else
 call check(d%code/=0,'missing WRITE capability is fatal without IOSTAT')
 endif
 d=diagnostic_t();call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code/=0.and.d%message=='name is not an authorized output resource', &
 'unauthorized WRITE cannot create resource')
 endif
 enddo
 print *,'PASS: function resource effects runtime checks:',checks
contains
 subroutine reset()
 d=diagnostic_t();inputs(1)=input_unit_t(unit=7,name='source',data='first'//nl)
 outputs(1)%name='sink'
 if(mode==1)then
 call initialize_io_registry(registry,d,inputs=inputs)
 else
 call initialize_io_registry(registry,d,outputs=outputs)
 endif
 call check(d%code==0,'initialize explicit capabilities')
 end subroutine
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'parse source')
 call verify_frontend(text,p,d);call check(d%code==0,'bind source')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,'FAIL ',checks,': ',label
 if(allocated(d%message))print *,d%message
 stop 1
 endif
 end subroutine
end program
