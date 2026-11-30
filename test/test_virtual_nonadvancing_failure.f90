! SPDX-License-Identifier: MIT
program test_virtual_nonadvancing_failure
use fi_ir, only: program_t, diagnostic_t
use fi_parser, only: parse_subset
use fi_frontend, only: verify_frontend
use fi_runtime, only: output_resource_t, io_registry_t, initialize_io_registry, get_output_resource, execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(*),parameter::open_one='open(u,file="one",action="write",status="replace")'//nl
character(*),parameter::pending='write(u,"(a)",advance="no") "prefix "'//nl
type(output_resource_t)::grants(2)
type(io_registry_t)::registry
type(program_t)::p
type(diagnostic_t)::d
character(:),allocatable::bytes
logical::exists

grants(1)%name='one'
grants(2)%name='two'
call reset_registry()
call run(open_one// &
    'open(v,file="two",action="write",status="replace")'//nl// &
    'write(v,"(a)") "other"'//nl//'close(v)'//nl// &
    pending//'write(u,"(i3)",advance="no") unset'//nl)
call require(d%code==2,'undefined second fragment fails')
call expect_bytes('one','prefix ')
call expect_bytes('two','other'//nl)
! The failed stage leaves both cursor and pending bytes intact.
call run('write(u,"(a)") "tail"'//nl//'close(u)'//nl)
call require(d%code==0,'follow-up uses pending cursor')
call expect_bytes('one','prefix tail'//nl)

call reset_registry()
call run(open_one//pending//'error stop 4'//nl)
call require(d%code==2,'ERROR STOP is not normal completion')
call expect_bytes('one','prefix ')

call reset_registry()
call run(open_one//pending//'stop 3'//nl)
call require(d%code==3.and.d%stop_status==3,'STOP 3 is normal completion')
call expect_bytes('one','prefix '//nl)

call reset_registry()
call run(open_one//'write(u,"(a)",advance="no") repeat("a",40000)'//nl// &
    'write(u,*) repeat("b",30000)'//nl)
call require(d%code==2,'pending plus advancing list transfer is record-bounded')
call expect_bytes('one',repeat('a',40000))

print '(a)', 'PASS: nonadvancing output retains pending state on failure'
contains
subroutine reset_registry()
d=diagnostic_t()
call initialize_io_registry(registry,d,outputs=grants)
call require(d%code==0,'initialize explicit grants')
end subroutine
subroutine run(body)
character(*),intent(in)::body
character(:),allocatable::src
src='program p'//nl//'integer::u,v,unset'//nl//'u=20'//nl//'v=21'//nl//body//'end program'//nl
d=diagnostic_t()
call parse_subset(src,p,d)
call require(d%code==0,'parse source')
call verify_frontend(src,p,d)
call require(d%code==0,'verify source')
call execute_program(p,d,io_registry=registry)
end subroutine
subroutine expect_bytes(name,want)
character(*),intent(in)::name,want
d=diagnostic_t()
call get_output_resource(registry,name,bytes,exists,d)
call require(d%code==0.and.exists,'inspect virtual resource')
call require(len(bytes)==len(want),'virtual resource byte length')
call require(bytes==want,'virtual resource contents')
end subroutine
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(ok)return
if(allocated(d%message))print '(a)',d%message
error stop label
end subroutine
end program
