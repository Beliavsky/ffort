! SPDX-License-Identifier: MIT
program test_rewind_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_runtime,only:execute_program,input_unit_t,input_resource_t,output_resource_t,io_registry_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q
 type(diagnostic_t)::d
 type(input_unit_t)::inputs(2)
 type(input_resource_t)::resources(1)
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 character(:),allocatable::data
 logical::exists
 integer::checks=0,j,pc,k
 call compile('integer::u=20,v=21,s,n'//nl//'character(20)::c'//nl// &
 'read(u,"(a)")'//nl//'read(u,*)n'//nl//'if(n/=11)error stop 1'//nl// &
 'read(v,*)n'//nl//'if(n/=31)error stop 2'//nl//'rewind u'//nl// &
 'read(u,"(a)")c'//nl//'if(trim(c)/="header")error stop 3'//nl// &
 'read(v,*)n'//nl//'if(n/=32)error stop 4'//nl// &
 'read(u,*)n'//nl//'read(u,*,iostat=s)n'//nl//'if(s>=0)error stop 5'//nl// &
 'read(u,*,iostat=s)n'//nl//'if(s<=0)error stop 6'//nl// &
 'rewind(unit=u,iostat=s)'//nl//'if(s/=0)error stop 7'//nl// &
 'read(u,"(a)")'//nl//'read(u,*)n'//nl//'if(n/=11)error stop 8')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'header skip, both syntaxes, EOF reset and per-unit isolation')
 call compile('integer::u=20,s'//nl//'rewind(u,iostat=s)'//nl//'if(s/=0)error stop 1'//nl// &
 'read(u,"(a)",iostat=s)'//nl//'if(s>=0)error stop 2'//nl// &
 'rewind u'//nl//'read(u,"(a)",iostat=s)'//nl//'if(s>=0)error stop 3')
 call reset();inputs(1)%data='';call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'empty file can rewind after EOF')
 call compile('integer::u=99,s'//nl//'rewind(u,iostat=s)'//nl//'if(s==0)error stop 1'//nl// &
 'u=0'//nl//'rewind(u,iostat=s)'//nl//'if(s==0)error stop 2')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'unconnected and invalid unit status')
 call compile('integer::u=99'//nl//'rewind u')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code/=0,'unconnected without status fails')
 call compile('integer::u,s'//nl//'open(newunit=u,file="sink",status="replace")'//nl// &
 'write(u,"(a)")"before"'//nl//'rewind(u,iostat=s)'//nl//'if(s==0)error stop 1'//nl// &
 'write(u,"(a)")"after"'//nl//'close(u)')
 resources(1)=input_resource_t(name='source',data='x'//nl);outputs(1)=output_resource_t(name='sink')
 call initialize_io_registry(registry,d,resources=resources,outputs=outputs)
 call check(d%code==0,'registry setup')
 call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'output unit rewind rejected by status')
 call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='before'//nl//'after'//nl,'failed rewind preserves output cursor')
 call compile('integer::u=20,s'//nl//'rewind(u,iostat=s)')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_rewind)pc=j
 enddo
 call check(pc>0,'REWIND opcode')
 do k=1,8
  q=p
  select case(k)
  case(1);q%code(pc)%a=0
  case(2);q%code(pc)%a=q%ne+1
  case(3);q%code(pc)%b=q%code(pc)%a
  case(4);q%code(pc)%items=[1]
  case(5);q%code(pc)%format='(a)'
  case(6);q%code(pc)%component=1
  case(7);q%code(pc)%target=1
  case(8);q%code(pc)%advance_mode=1
  end select
  call check(.not.valid_rewind(q,q%code(pc)),'forged REWIND metadata rejected')
  call reset();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'runtime rejects forged REWIND')
 enddo
 print '(a,i0)','REWIND runtime checks passed: ',checks
contains
 subroutine compile(body)
  character(*),intent(in)::body
  call parse_subset('program p'//nl//body//nl//'end program',p,d)
  call check(d%code==0,'parse source')
 end subroutine
 subroutine reset()
  inputs(1)=input_unit_t(unit=20,name='source',data='header'//nl//'11'//nl)
  inputs(2)=input_unit_t(unit=21,name='other',data='31'//nl//'32'//nl)
  d=diagnostic_t()
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  if(.not.ok)then
   print *,label
   if(allocated(d%message))print *,d%message
   error stop 1
  endif
  checks=checks+1
 end subroutine
end program
