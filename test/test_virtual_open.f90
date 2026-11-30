! SPDX-License-Identifier: MIT
program test_virtual_open
use iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:input_resource_t,input_unit_t,io_registry_t,initialize_io_registry,execute_program
implicit none
type(input_resource_t)::resources(2),bad(1)
type(input_unit_t)::legacy(2)
type(io_registry_t)::registry
type(program_t)::p
type(diagnostic_t)::d
character(*),parameter::nl=new_line('a')
integer::checks,k
checks=0
resources(1)%name='alpha';resources(1)%data='11'//nl//'22'//nl
resources(2)%name='beta';resources(2)%data='33'//nl
call initialize_io_registry(registry,d,resources=resources)
call expect(d%code==0,'initialize')
call run('integer::u,s,x'//nl//'u=20'//nl// &
 'open(u,file="alpha",action="read",status="old",iostat=s)'//nl// &
 'if(s/=0)error stop 1'//nl//'read(u,*)x'//nl//'if(x/=11)error stop 2')
! Repeated OPEN must preserve the cursor across separate execute_program calls.
call run('integer::u,s,x'//nl//'u=20'//nl// &
 'open(u,file="alpha",action="read",status="old",iostat=s)'//nl// &
 'read(u,*)x'//nl//'if(x/=22.or.s/=0)error stop 3')
call run('integer::u,s'//nl//'u=20'//nl//'close(u,status="keep",iostat=s)'//nl// &
 'if(s/=0)error stop 4'//nl//'close(u,iostat=s)'//nl//'if(s/=0)error stop 5')
! Persistent registry can rebind a closed unit to another authorized resource.
call run('integer::u,s,x'//nl//'u=20'//nl// &
 'open(u,file="beta",action="read",status="old",iostat=s)'//nl// &
 'read(u,*)x'//nl//'if(x/=33.or.s/=0)error stop 6'//nl//'close(u)')
call run('integer::u,s,x'//nl//'u=20'//nl// &
 'open(u,file="alpha",action="read",status="old")'//nl// &
 'open(u,file="beta",action="read",status="old",iostat=s)'//nl// &
 'if(s/=505)error stop 7'//nl//'read(u,*)x'//nl//'if(x/=11)error stop 8'//nl// &
 'u=21'//nl//'open(u,file="alpha",action="read",status="old",iostat=s)'//nl// &
 'if(s/=506)error stop 9')
! Undefined FILE fails before status/connection commit, even at final instruction.
call compile('integer::u,s'//nl//'character(5)::f'//nl//'u=20'//nl// &
 'open(u,file=f,action="read",status="old",iostat=s)')
call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'undefined FILE fatal')
d=diagnostic_t()
call run('integer::u,x'//nl//'u=20'//nl//'read(u,*)x'//nl//'if(x/=22)error stop 10')
! Operational failure with no IOSTAT leaves the existing connection/cursor intact.
call compile('integer::u'//nl//'u=20'//nl//'open(u,file="missing",action="read",status="old")')
call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'unknown resource fatal without status')
d=diagnostic_t()
call run('integer::u,s'//nl//'logical::o'//nl//'u=20'//nl//'inquire(unit=u,opened=o,iostat=s)'//nl// &
 'if(.not.o.or.s/=0)error stop 11'//nl//'close(u)')
! Capture UNIT before writing aliased IOSTAT.
call run('integer::u,x'//nl//'u=20'//nl// &
 'open(u,file="alpha",action="read",status="old",iostat=u)'//nl// &
 'if(u/=0)error stop 12'//nl//'u=20'//nl//'read(u,*)x'//nl//'if(x/=11)error stop 13')
! Every staged allocation failure, including an unused fault point, retains registry.
do k=1,5
 d=diagnostic_t()
 call initialize_io_registry(registry,d,resources=resources,fail_allocation_at=k)
 call expect(d%code/=0,'injected initialization failure')
 d=diagnostic_t()
 call run('integer::u,s'//nl//'logical::o'//nl//'u=20'//nl// &
  'inquire(unit=u,opened=o,iostat=s)'//nl//'if(.not.o.or.s/=0)error stop 14')
end do
call run('integer::u,x'//nl//'u=20'//nl//'read(u,*)x'//nl//'if(x/=22)error stop 15'//nl//'close(u)')
bad(1)%name='replacement';bad(1)%data=repeat('x',1048577)
d=diagnostic_t();call initialize_io_registry(registry,d,resources=bad)
call expect(d%code/=0,'oversized initialization rejected')
d=diagnostic_t()
call run('integer::u,x'//nl//'u=20'//nl//'open(u,file="alpha",action="read",status="old")'//nl// &
 'read(u,*)x'//nl//'if(x/=11)error stop 16'//nl//'close(u)')
! Budget failure before commit cannot create a new connection.
call compile('integer::s'//nl//'open(24,file="beta",action="read",status="old",iostat=s)')
call execute_program(p,d,max_steps=1_int64,io_registry=registry)
call expect(d%code/=0,'budget failure')
d=diagnostic_t()
call run('integer::u,s'//nl//'logical::o'//nl//'u=24'//nl//'inquire(unit=u,opened=o,iostat=s)'//nl// &
 'if(o.or.s/=0)error stop 20')
! Legacy adapter retains owned bytes/name and closed-state compatibility.
legacy(1)=input_unit_t(unit=20,data=resources(1)%data,name='alpha')
legacy(2)=input_unit_t(unit=21,data=resources(2)%data,name='beta')
call compile('integer::u,x'//nl//'u=20'//nl//'read(u,*)x'//nl//'close(u)')
call execute_program(p,d,input_units=legacy)
call expect(d%code==0.and..not.legacy(1)%connected,'legacy closed copyback')
call expect(legacy(1)%data==resources(1)%data.and.legacy(1)%name=='alpha','legacy immutable resource')
call compile('integer::u,s,x'//nl//'u=20'//nl// &
 'open(u,file="beta",action="read",status="old",iostat=s)'//nl//'if(s/=508)error stop 17'//nl// &
 'open(u,file="alpha",action="read",status="old",iostat=s)'//nl// &
 'read(u,*)x'//nl//'if(x/=11.or.s/=0)error stop 18')
call execute_program(p,d,input_units=legacy)
call expect(d%code==0.and.legacy(1)%connected.and.legacy(1)%position==4,'legacy reopen copyback')
legacy(1)%position=7;legacy(1)%endfile=.true.
call compile('integer::u'//nl//'u=20'//nl//'close(u)')
call execute_program(p,d,input_units=legacy)
call expect(d%code==0.and..not.legacy(1)%connected.and.legacy(1)%position==7.and. &
 legacy(1)%endfile,'successful close retains inactive legacy fields')
legacy(1)%unit=processor_output_unit
d=diagnostic_t();call initialize_io_registry(registry,d,inputs=legacy)
call expect(d%code/=0,'reserved output binding forbidden')
! An operational error on a disconnected legacy record preserves inactive cursor fields.
legacy(1)%unit=20;legacy(1)%connected=.false.;legacy(1)%position=7;legacy(1)%endfile=.true.
call compile('integer::u,s'//nl//'u=20'//nl// &
 'open(u,file="missing",action="read",status="old",iostat=s)'//nl//'if(s/=504)error stop 21')
call execute_program(p,d,input_units=legacy)
call expect(d%code==0.and..not.legacy(1)%connected.and.legacy(1)%position==7.and. &
 legacy(1)%endfile,'failed open preserves disconnected legacy cursor')
! Legacy blank-but-nonempty identities remain valid byte bindings.
legacy(1)%unit=20;legacy(1)%name=' '
d=diagnostic_t();call initialize_io_registry(registry,d,inputs=legacy)
call expect(d%code==0,'legacy blank identity compatibility')
print *,'PASS: virtual OPEN registry checks:',checks
contains
subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 if(.not.ok)then
  print *,'FAIL ',label
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
 checks=checks+1
end subroutine
subroutine compile(body)
 character(*),intent(in)::body
 d=diagnostic_t()
 call parse_subset('program p'//nl//body//nl//'end program',p,d)
 call expect(d%code==0,'parse')
 call verify_frontend('program p'//nl//body//nl//'end program',p,d)
 call expect(d%code==0,'frontend')
end subroutine
subroutine run(body)
 character(*),intent(in)::body
 call compile(body)
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'execute registry')
end subroutine
end program
