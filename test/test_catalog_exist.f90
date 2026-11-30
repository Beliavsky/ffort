! SPDX-License-Identifier: MIT
program test_catalog_exist
use iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:input_resource_t,io_registry_t,initialize_io_registry,execute_program,evaluate_constant
implicit none
type(input_resource_t)::resources(2)
type(io_registry_t)::registry
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(*),parameter::nl=new_line('a')
character(:),allocatable::source
integer::checks,e,j
checks=0
resources(1)%name='alpha';resources(1)%data='11'//nl//'22'//nl
resources(2)%name='beta';resources(2)%data='33'//nl
call initialize_io_registry(registry,d,resources=resources)
call expect(d%code==0,'initialize')
call run('integer::u,s,n'//nl//'logical::tf,o'//nl//'u=27'//nl// &
 'inquire(file="alpha",exist=tf,iostat=s)'//nl//'if(.not.tf.or.s/=0)error stop 1'//nl// &
 'inquire(unit=u,opened=o)'//nl//'if(o)error stop 2'//nl// &
 'open(u,file="alpha",action="read",status="old")'//nl//'read(u,*)n'//nl// &
 'if(n/=11)error stop 3'//nl//'inquire(file="alpha",exist=tf,iostat=s)'//nl// &
 'read(u,*)n'//nl//'if(n/=22.or..not.tf.or.s/=0)error stop 4'//nl//'close(u)'//nl// &
 'inquire(file="alpha",exist=tf)'//nl//'if(.not.tf)error stop 5')
call run('integer::s'//nl//'logical::tf'//nl// &
 'inquire(file="missing",exist=tf,iostat=s)'//nl//'if(tf.or.s/=0)error stop 6'//nl// &
 'inquire(file="",exist=tf,iostat=s)'//nl//'if(tf.or.s/=0)error stop 7'//nl// &
 'inquire(file="   ",exist=tf,iostat=s)'//nl//'if(tf.or.s/=0)error stop 8')
call run('integer::s'//nl//'logical::tf'//nl//'character(1)::f'//nl//'tf=.true.'//nl//'f=achar(0)'//nl// &
 'inquire(file=f,exist=tf,iostat=s)'//nl//'if(.not.tf.or.s/=502)error stop 9')
source='program p'//nl//'character(5)::undefined_name'//nl// &
 'if(.not.exists("alpha"))error stop 10'//nl//'if(exists("missing"))error stop 11'//nl// &
 'if(kind(exists(undefined_name))/=4)error stop 12'//nl// &
 'if(storage_size(exists(undefined_name))/=32)error stop 13'//nl// &
 'if(.not.outer("beta"))error stop 14'//nl//'contains'//nl// &
 'function exists(name)result(tf)'//nl//'character(*),intent(in)::name'//nl//'logical::tf'//nl// &
 'inquire(file=name,exist=tf)'//nl//'end function'//nl// &
 'function outer(name)result(tf)'//nl//'character(*),intent(in)::name'//nl//'logical::tf'//nl// &
 'tf=exists(name)'//nl//'end function'//nl//'end program'
call compile_source();call execute_program(p,d,io_registry=registry)
call expect(d%code==0,'ordinary functions and unevaluated inquiries')
e=0
do j=1,p%ne
 if(p%expressions(j)%kind==ex_user_call)then
  e=j;exit
 endif
enddo
call expect(e>0,'function call root')
d=diagnostic_t();call evaluate_constant(p,e,v,d)
call expect(d%code/=0,'query function not constant-folded')
! Ambiguity updates only status, including inside an ordinary function.
resources(2)%name='alpha '
d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
call expect(d%code==0,'duplicate catalog retained')
call run('integer::s'//nl//'logical::tf'//nl//'tf=.true.'//nl// &
 'inquire(file="alpha",exist=tf,iostat=s)'//nl//'if(.not.tf.or.s/=503)error stop 15')
call run('if(.not.probe())error stop 16'//nl//'contains'//nl// &
 'function probe()result(tf)'//nl//'logical::tf'//nl//'integer::s'//nl//'tf=.true.'//nl// &
 'inquire(file="alpha",exist=tf,iostat=s)'//nl//'if(s/=503)error stop 17'//nl//'end function')
source='program p'//nl//'logical::tf'//nl//'inquire(file="alpha",exist=tf)'//nl//'end program'
call compile_source();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'ambiguity without status fatal')
! An undefined output remains undefined after a status-only failure.
source='program p'//nl//'logical::tf'//nl//'integer::s'//nl// &
 'inquire(file="alpha",exist=tf,iostat=s)'//nl//'if(tf)error stop 18'//nl//'end program'
call compile_source();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'ambiguity does not define EXIST')
if(allocated(d%message))call expect(index(d%message,'uninitialized')>0,'undefined diagnostic')
print *,'PASS: catalog EXIST runtime checks:',checks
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
subroutine compile_source()
 d=diagnostic_t();call parse_subset(source,p,d);call expect(d%code==0,'parse')
 call verify_frontend(source,p,d);call expect(d%code==0,'frontend')
end subroutine
subroutine run(body)
 character(*),intent(in)::body
 source='program p'//nl//body//nl//'end program'
 call compile_source();call execute_program(p,d,io_registry=registry);call expect(d%code==0,'run')
end subroutine
end program
