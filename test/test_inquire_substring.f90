! SPDX-License-Identifier: MIT
program test_inquire_substring
use iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:input_resource_t,output_resource_t,io_registry_t,initialize_io_registry,execute_program
implicit none
type(input_resource_t)::inputs(2)
type(output_resource_t)::outputs(1)
type(io_registry_t)::registry
type(program_t)::p,bad,healthy
type(diagnostic_t)::d
character(*),parameter::nl=new_line('a')
character(:),allocatable::source
integer::checks=0,j,query,root,k,param,mutable,init
inputs(1)%name='alpha';inputs(1)%data='11'//nl//'22'//nl
inputs(2)%name='../literal/path';inputs(2)%data=''
outputs(1)%name='result'
d=diagnostic_t();call initialize_io_registry(registry,d,resources=inputs,outputs=outputs)
call expect(d%code==0,'initialize explicit authority')
call run('integer::n,s,u,x'//nl//'logical::tf'//nl//'character(12)::f'//nl// &
 "f='alpha/';n=6;u=27"//nl//'inquire(file=f(1:n-1),exist=tf,iostat=n)'//nl// &
 'if(.not.tf.or.n/=0)error stop 1'//nl// &
 "open(u,file='alpha',action='read',status='old')"//nl//'read(u,*)x'//nl// &
 'inquire(file=f(:5),exist=tf)'//nl//'read(u,*)x'//nl// &
 'if(.not.tf.or.x/=22)error stop 2'//nl//'close(u)'//nl// &
 "f='alpha'"//nl//'inquire(file=f(:),exist=tf)'//nl//'if(.not.tf)error stop 3')
healthy=p
call run('logical::tf'//nl//'character(32)::f'//nl// &
 "f='../literal/path/'"//nl//'inquire(file=f(:15),exist=tf)'//nl//'if(.not.tf)error stop 1'//nl// &
 "f='/etc/passwd'"//nl//'inquire(file=f(:11),exist=tf)'//nl//'if(tf)error stop 2'//nl// &
 'inquire(file=f(2:1),exist=tf)'//nl//'if(tf)error stop 3')
call run('logical::tf'//nl//'integer::u'//nl//'character(7)::f'//nl// &
 "u=28;f='result/'"//nl//'inquire(file=f(:6),exist=tf)'//nl//'if(tf)error stop 1'//nl// &
 "open(u,file='result',action='write',status='replace')"//nl// &
 'inquire(file=f(:6),exist=tf)'//nl//'if(.not.tf)error stop 2'//nl//'close(u)'//nl// &
 'inquire(file=f(:6),exist=tf)'//nl//'if(.not.tf)error stop 3')
call run('character(:),allocatable::f'//nl//'logical::tf'//nl// &
 "f='alpha/'"//nl//'if(.not.exists(f,6))error stop 1'//nl// &
 'contains'//nl//'function exists(x,n)result(tf)'//nl// &
 'character(*),intent(in)::x'//nl//'integer,intent(in)::n'//nl//'logical::tf'//nl// &
 'inquire(file=x(1:n-1),exist=tf)'//nl//'end function')
call run('character(6),parameter::f="alpha/"'//nl//'integer,parameter::n=6'//nl// &
 'logical::tf'//nl//'inquire(file=f(:n-1),exist=tf)'//nl//'if(.not.tf)error stop 1')
! Operational invalid-name failure preserves EXIST, captures bound before IOSTAT.
call run('character(2)::f'//nl//'logical::tf'//nl//'integer::s'//nl// &
 'f=achar(0)//"x";s=1;tf=.true.'//nl//'inquire(file=f(:s),exist=tf,iostat=s)'//nl// &
 'if(.not.tf.or.s/=502)error stop 1')
call compile('character(5)::f="alpha"'//nl//'logical::tf=.true.'//nl//'integer::s=77'//nl// &
 'inquire(file=f(:6),exist=tf,iostat=s)')
d=diagnostic_t();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'bounds fail rather than suppressed by IOSTAT')
! Mutation checks exercise guards before evaluator dereferences malformed edges.
call compile('character(6)::f="alpha/"'//nl//'logical::tf'//nl//'integer::n=6'//nl// &
 'inquire(file=f(:n-1),exist=tf)')
query=0
do j=1,p%nc
 if(p%code(j)%op==op_inquire_exist)query=j
enddo
call expect(query>0,'query located');root=p%code(query)%a
 do k=1,7
 bad=p
 select case(k)
 case(1);bad%expressions(root)%right=root
 case(2);bad%expressions(root)%right=p%ne+1
 case(3);bad%expressions(root)%rank=1
 case(4);bad%expressions(root)%character_len=6
 case(5);bad%expressions(root)%third=1
 case(6);bad%expressions(root)%symbol=p%ns+1
 case(7);bad%expressions(root)%real_kind=8
 end select
 call expect(.not.valid_registry_inquire(bad,bad%code(query)),'forged substring rejected by IR guard')
 d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
 call expect(d%code/=0,'forged substring rejected at runtime')
 enddo
call compile('character(6),parameter::f="alpha/"'//nl//'integer,parameter::n=6'//nl// &
 'logical::tf'//nl//'inquire(file=f(:n-1),exist=tf)')
do k=1,4
 bad=p
 do j=1,bad%ns
  if(k==1.and.bad%symbols(j)%name=='n')bad%symbols(j)%constant_value%i=5_int64
  if(k==2.and.bad%symbols(j)%name=='f')bad%symbols(j)%constant_value%s='other/'
 enddo
 if(k==3)bad%nm=-1
 if(k==4)bad%nm=size(bad%modules)+1
 d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
 call expect(d%code/=0,'forged PARAMETER cache rejected before FILE evaluation')
enddo
! New substring-bound proof must reject hostile initializer dependencies,
! independently of the existing whole-FILE CHARACTER PARAMETER checks.
call compile('character(6)::f="alpha/"'//nl//'integer,parameter::n=6'//nl// &
 'integer::m=6'//nl//'logical::tf'//nl//'inquire(file=f(:n-1),exist=tf)')
param=0;mutable=0;query=0
do j=1,p%ns
 if(p%symbols(j)%name=='n')param=j
 if(p%symbols(j)%name=='m')mutable=j
enddo
do j=1,p%nc
 if(p%code(j)%op==op_inquire_exist)query=j
enddo
call expect(min(param,mutable,query)>0,'bound dependency mutation inputs located')
init=p%symbols(param)%initializer_expr
root=p%code(query)%a
do k=1,4
 bad=p
 select case(k)
 case(1)
  bad%expressions(init)%kind=ex_variable
  bad%expressions(init)%symbol=mutable
  bad%expressions(init)%value=value_t()
 case(2)
  ! Redirect the initializer to its own later bound reference.
  bad%symbols(param)%initializer_expr=bad%expressions(bad%expressions(root)%right)%left
 case(3)
  bad%expressions(init)%kind=ex_call
  bad%expressions(init)%value=value_t()
 case(4)
  bad%expressions(init)%scope=bad%expressions(init)%scope+1
 end select
 call expect(.not.valid_registry_inquire(bad,bad%code(query)), &
  'hostile bound PARAMETER dependency rejected by IR guard')
 d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
 call expect(d%code/=0,'hostile bound PARAMETER dependency rejected at runtime')
enddo
call compile('character(6)::f="alpha/"'//nl//'integer::n=0'//nl//'logical::tf'//nl// &
 'inquire(file=f(:5/n),exist=tf)')
d=diagnostic_t();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'substring bound division by zero fails')
call compile('character(6)::f="alpha/"'//nl//'integer::n=2147483647'//nl//'logical::tf'//nl// &
 'inquire(file=f(:n+1),exist=tf)')
d=diagnostic_t();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'substring bound arithmetic overflow fails')
call compile('character(:),allocatable::f'//nl//'logical::tf'//nl//'inquire(file=f(:1),exist=tf)')
d=diagnostic_t();call execute_program(p,d,io_registry=registry)
call expect(d%code/=0,'unallocated deferred CHARACTER FILE base fails')
p=healthy;d=diagnostic_t();call execute_program(p,d,io_registry=registry)
call expect(d%code==0,'healthy registry retry after errors')
print *,'PASS: INQUIRE substring native checks:',checks
contains
subroutine expect(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,'FAIL: ',label
 if(allocated(d%message))print *,d%message
 error stop 1
endif
checks=checks+1
end subroutine
subroutine compile(body)
character(*),intent(in)::body
source='program p'//nl//body//nl//'end program'
d=diagnostic_t();call parse_subset(source,p,d);call expect(d%code==0,'parse')
call verify_frontend(source,p,d);call expect(d%code==0,'frontend')
end subroutine
subroutine run(body)
character(*),intent(in)::body
call compile(body)
d=diagnostic_t();call execute_program(p,d,io_registry=registry);call expect(d%code==0,'execute')
end subroutine
end program
