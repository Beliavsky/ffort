program test_native_fixed_component_guards
use, intrinsic :: iso_fortran_env, only: int64
use fi_ir
use fi_driver, only: compile_program
use fi_runtime, only: execute_program
implicit none
character(*),parameter :: nl=new_line('a')
character(*),parameter :: source= &
    'module m'//nl//'implicit none'//nl//'type box'//nl//'integer :: a(-2:2)=7'//nl// &
    'end type'//nl//'contains'//nl//'subroutine consume(x)'//nl//'type(box),intent(in)::x'//nl// &
    'if (x%a(-2)/=7) error stop 1'//nl//'end subroutine'//nl//'end module'//nl// &
    'program p'//nl//'use m'//nl//'implicit none'//nl//'type(box)::q'//nl// &
    'q%a(0)=8'//nl//'if (kind(size(q%a))/=4) error stop 2'//nl//'end program'
type(program_t)::p,q
type(diagnostic_t)::d
type(value_t)::incoming(1)
integer::j,t,f,sz,setter
call compile_program(source,p,d)
call require(d%code==0,'compile fixture')
call execute_program(p,d)
call require(d%code==0,'baseline execute')
t=0;f=0;sz=0;setter=0
do j=1,p%nt
    if(p%derived_types(j)%name=='box') t=j
end do
do j=1,p%np
    if(p%procedures(j)%name=='consume') f=j
end do
do j=1,p%ne
    if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='size') sz=j
end do
do j=p%entry_pc,p%nc
    if(p%code(j)%op==op_assign.and.p%code(j)%component==1) setter=j
end do
call require(min(t,f,sz,setter)>0,'identify fixture IR')
q=p
q%derived_types(t)%component_lower(1)=-3_int64
d=diagnostic_t()
call execute_program(q,d)
call require(d%code==2.and.index(d%message,'bound cache differs')/=0,'forged lower-bound cache')
q=p
q%expressions(sz)%op='allocated'
q%expressions(sz)%typ=ty_logical
d=diagnostic_t()
call execute_program(q,d)
call require(d%code==2.and.index(d%message,'KIND ALLOCATED target')/=0,'KIND cannot hide ALLOCATED')
q=p
q%code(setter)%op=op_deallocate
q%code(setter)%a=0;q%code(setter)%b=0;q%code(setter)%third=0
if(allocated(q%code(setter)%items)) deallocate(q%code(setter)%items)
allocate(q%code(setter)%items(0))
d=diagnostic_t()
call execute_program(q,d)
call require(d%code==2.and.index(d%message,'not an allocatable array')/=0,'forged fixed DEALLOCATE')
incoming(1)=value_t(tag=ty_derived_base+t)
allocate(incoming(1)%record)
allocate(incoming(1)%record%components(1),incoming(1)%record%component_defined(1))
associate(x=>incoming(1)%record)
    x%components(1)%tag=ty_integer
    x%component_defined=.true.
end associate
d=diagnostic_t()
call execute_program(p,d,procedure_index=f,argument_values=incoming)
call require(d%code==2.and.index(d%message,'invalid component array payload')/=0,'missing fixed payload ingress')
associate(c=>incoming(1)%record%components(1))
    allocate(c%array)
    c%array%rank=1
    ! Valid-size arrays with noncanonical declared bound identity.
    c%array%lower=[-1_int64,1_int64];c%array%upper=[3_int64,1_int64]
    allocate(c%array%defined(5),source=.true.)
    allocate(c%array%integers(5),source=7_int64)
end associate
d=diagnostic_t()
call execute_program(p,d,procedure_index=f,argument_values=incoming)
call require(d%code==2.and.index(d%message,'invalid component array payload')/=0,'shifted fixed payload ingress')
print '(a)','PASS: fixed component native guards'
contains
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(ok)return
write(*,'(a)')label
if(allocated(d%message))write(*,'(a)')d%message
error stop 1
end subroutine
end program
