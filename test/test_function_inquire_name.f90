! SPDX-License-Identifier: MIT
program test_function_inquire_name
use fi_ir
use fi_parser, only: parse_subset
use fi_frontend, only: verify_frontend
use fi_runtime, only: execute_program, input_unit_t
implicit none
character(*),parameter::nl=new_line('a')
type(program_t)::p,q,base
type(diagnostic_t)::d
type(value_t)::v,noargs(0)
type(input_unit_t)::inputs(1)
character(:),allocatable::source
integer::checks=0,j,k,f,pc,parent
source='module m'//nl//'contains'//nl// &
 'function file_of_unit(iunit) result(xfile)'//nl// &
 'integer,intent(in)::iunit'//nl//'character(12)::xfile'//nl//'logical::connected'//nl// &
 'inquire(unit=iunit,opened=connected)'//nl//'if(connected)then'//nl// &
 'inquire(unit=iunit,name=xfile)'//nl//'else'//nl//'xfile="UNCONNECTED"'//nl//'endif'//nl// &
 'end function'//nl//'function outer() result(r)'//nl//'character(12)::r'//nl// &
 'r=file_of_unit(17)'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'character(12)::s'//nl// &
 's=outer()'//nl//'if(s/="input.dat")error stop 1'//nl// &
 's=file_of_unit(23)'//nl//'if(s/="UNCONNECTED")error stop 2'//nl//'end program'
call compile(source);base=p;f=0;parent=0;pc=0
 do j=1,p%np
  if(p%procedures(j)%name=='file_of_unit')f=j
  if(p%procedures(j)%name=='outer')parent=j
 enddo
 do j=1,p%nc
  if(p%code(j)%op==op_inquire_name)pc=j
 enddo
call check(f>0.and.pc>0.and.parent>0,'find ordinary inquiry')
call reset()
call execute_program(p,d,input_units=inputs)
call check(d%code==0,'ordinary NAME and wrapper')
call unchanged()
! Direct invocation receives the same guards as a checked source program.
do k=1,4
 q=base
 select case(k)
 case(1);q%procedures(f)%is_pure=.true.
 case(2);q%procedures(f)%is_simple=.true.
 case(3);q%procedures(f)%is_elemental=.true.
 case(4);q%code(pc)%b=q%code(pc)%a
 end select
 call check(.not.valid_inquire_name(q,q%code(pc)),'invalid owner or target metadata')
 call reset()
 call execute_program(q,d,procedure_index=parent,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0,'direct bad metadata rejects')
 call unchanged()
enddo
! Missing NAME metadata still cannot discover a host filename.
p=base;call reset();deallocate(inputs(1)%name)
call execute_program(p,d,procedure_index=parent,procedure_value=v,argument_values=noargs,input_units=inputs)
call check(d%code/=0,'unnamed virtual connection rejects')
call check(inputs(1)%position==5.and.inputs(1)%endfile,'unnamed retains cursor')
! Ordinary queries within output retain the nested-I/O exclusion.
source='program p'//nl//'print *,query()'//nl//'contains'//nl// &
 'function query() result(r)'//nl//'character(12)::r'//nl//'integer::u'//nl//'u=17'//nl// &
 'inquire(unit=u,name=r)'//nl//'end function'//nl//'end program'
call compile(source);call reset()
call execute_program(p,d,input_units=inputs)
call check(d%code/=0,'ordinary NAME nested output rejects')
call unchanged()
print *, 'PASS: ordinary NAME inquiry checks:',checks
contains
subroutine reset()
inputs(1)=input_unit_t(unit=17,position=5,endfile=.true.,data='abc'//nl,name='input.dat')
d=diagnostic_t();v=value_t()
end subroutine
subroutine unchanged()
call check(inputs(1)%position==5.and.inputs(1)%endfile,'cursor unchanged')
call check(inputs(1)%data=='abc'//nl.and.inputs(1)%name=='input.dat','bytes and name unchanged')
end subroutine
subroutine compile(text)
character(*),intent(in)::text
call parse_subset(text,p,d);call check(d%code==0,'parse')
call verify_frontend(text,p,d);call check(d%code==0,'source binding')
end subroutine
subroutine check(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
checks=checks+1
if(.not.ok)then
 print *, 'FAIL ',checks,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
endif
end subroutine
end program
