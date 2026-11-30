program independent_registry_state
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:input_resource_t,input_unit_t,io_registry_t,initialize_io_registry,execute_program
implicit none
type(input_resource_t)::res(1),replacement(1),many(33)
type(input_unit_t)::legacy(1)
type(io_registry_t)::reg
type(program_t)::p
type(diagnostic_t)::d
integer::k,checks
character(*),parameter::nl=new_line('a')
checks=0
res(1)%name='a';res(1)%data='1'//nl//'2'//nl//'3'//nl
replacement(1)%name='b';replacement(1)%data='9'//nl
! Test every staged initialization failure against an already advanced connection.
do k=1,5
 d=diagnostic_t();call initialize_io_registry(reg,d,resources=res);call ok(d%code==0,'initialize')
 call run('integer::u,x'//nl//'u=20'//nl// &
 'open(u,file="a",action="read",status="old")'//nl//'read(u,*)x'//nl//'if(x/=1)error stop 1')
 d=diagnostic_t();call initialize_io_registry(reg,d,resources=replacement,fail_allocation_at=k)
 call ok(d%code/=0,'fault must reject')
 call run('integer::u,x,s'//nl//'u=20'//nl// &
 'open(u,file="b",action="read",status="old",iostat=s)'//nl//'if(s/=504)error stop 2'//nl// &
 'read(u,*)x'//nl//'if(x/=2)error stop 3')
end do
! Oversized catalog initialization is atomic too.
do k=1,33
 many(k)%name='duplicate';many(k)%data='0'//nl
end do
d=diagnostic_t();call initialize_io_registry(reg,d,resources=many);call ok(d%code/=0,'33 resources rejected')
call run('integer::u,x'//nl//'u=20'//nl//'read(u,*)x'//nl//'if(x/=3)error stop 4')
! Caller-owned authorized bytes were copied, not retained by reference.
d=diagnostic_t();call initialize_io_registry(reg,d,resources=res);call ok(d%code==0,'reinitialize')
res(1)%data='99'//nl;res(1)%name='changed'
call run('integer::u,x'//nl//'u=20'//nl// &
 'open(u,file="a",action="read",status="old")'//nl//'read(u,*)x'//nl//'if(x/=1)error stop 5')
! Mutually exclusive execution APIs fail before either state changes.
legacy(1)=input_unit_t(unit=30,name='legacy',data='7'//nl)
call compile('integer::u'//nl//'u=20'//nl//'close(u)')
call execute_program(p,d,io_registry=reg,input_units=legacy);call ok(d%code/=0,'mutually exclusive APIs')
call ok(legacy(1)%connected.and.legacy(1)%position==1,'legacy untouched')
call run('integer::u,x'//nl//'u=20'//nl//'read(u,*)x'//nl//'if(x/=2)error stop 6')
print *,'PASS independent registry checks',checks
contains
subroutine ok(v,label)
 logical,intent(in)::v
 character(*),intent(in)::label
 if(.not.v)then
 print *,'FAIL ',label
 if(allocated(d%message))print *,d%message
 error stop 1
 endif
 checks=checks+1
end subroutine
subroutine compile(body)
 character(*),intent(in)::body
 character(:),allocatable::src
 src='program probe'//nl//body//nl//'end program'
 d=diagnostic_t();call parse_subset(src,p,d);call ok(d%code==0,'parse')
 call verify_frontend(src,p,d);call ok(d%code==0,'frontend')
end subroutine
subroutine run(body)
 character(*),intent(in)::body
 call compile(body);call execute_program(p,d,io_registry=reg);call ok(d%code==0,'execute')
end subroutine
end program
