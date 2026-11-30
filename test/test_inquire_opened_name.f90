! SPDX-License-Identifier: MIT
program test_inquire_opened_name
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,input_unit_t,validate_scalar_session_program
implicit none
character(*),parameter::nl=new_line('a')
type(program_t)::p,q
type(diagnostic_t)::d
type(input_unit_t)::inputs(1)
character(:),allocatable::source
integer::j,k,pc,last,checks
checks=0
source='program p'//nl//'integer::iu'//nl//'logical::fopened'//nl// &
 'character(12)::fname'//nl//'iu=17'//nl// &
 'inquire(unit=iu,opened=fopened,name=fname)'//nl// &
 'if(.not.fopened.or.fname/="registered")error stop 1'//nl//'iu=18'//nl// &
 'inquire(name=fname,opened=fopened,unit=iu)'//nl// &
 'if(fopened)error stop 2'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'parse')
call verify_frontend(source,p,d);call expect(d%code==0,'adapter')
pc=0;last=0
do j=1,p%nc
 if(p%code(j)%op/=op_inquire_opened_name)cycle
 if(pc==0)pc=j
 last=j
enddo
call expect(pc>0.and.last>pc,'compound opcode')
do k=1,10
 q=p
 select case(k)
 case(1);q%code(pc)%a=0
 case(2);q%code(pc)%b=0
 case(3);q%code(pc)%c=0
 case(4);q%code(pc)%c=q%code(pc)%b
 case(5);q%code(pc)%d=1
 case(6);q%code(pc)%third=1
 case(7);q%code(pc)%err_target=1
 case(8);q%code(pc)%items=[integer::]
 case(9);q%code(pc)%lexical_block=1
 case(10);q%code(pc)%a=q%code(pc)%a+huge(0)/2
 end select
 call expect(.not.valid_inquire_opened_name(q,q%code(pc)),'malformed metadata rejects')
 call verify_frontend(source,q,d);call expect(d%code/=0,'mutated source adapter rejects')
enddo
! These alternate roots have identical declaration identity, but are not
! the occurrences originally bound to the first inquiry.
do k=1,3
 q=p
 select case(k)
 case(1);q%code(pc)%a=q%code(last)%a
 case(2);q%code(pc)%b=q%code(last)%b
 case(3);q%code(pc)%c=q%code(last)%c
 end select
 call expect(valid_inquire_opened_name(q,q%code(pc)),'alternate occurrence is canonical')
 call verify_frontend(source,q,d);call expect(d%code/=0,'incorrect source occurrence rejected')
enddo
inputs(1)=input_unit_t(unit=17,position=5,endfile=.true.,data='abc'//nl,name='registered')
d=diagnostic_t()
call execute_program(p,d,input_units=inputs);call expect(d%code==0,'named connection and unbound unit')
call expect(inputs(1)%position==5.and.inputs(1)%endfile.and.inputs(1)%data=='abc'//nl,'registry untouched')
call validate_scalar_session_program(p,d);call expect(d%code/=0,'retained REPL stays closed')
source='program p'//nl//'integer::iu'//nl//'logical::fopened'//nl// &
 'character(12)::fname'//nl//'iu=17'//nl//'fname="before"'//nl// &
 'inquire(unit=iu,opened=fopened,name=fname)'//nl// &
 'if(.not.fopened)error stop 3'//nl//'if(fname=="before")error stop 4'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'unnamed parse')
call verify_frontend(source,p,d);call expect(d%code==0,'unnamed adapter')
deallocate(inputs(1)%name)
call execute_program(p,d,input_units=inputs)
call expect(d%code/=0,'unnamed connected unit makes NAME undefined')
call expect(allocated(d%message),'undefined name diagnostic')
call expect(index(d%message,'read of uninitialized variable fname')>0,'NAME is actually undefined')
call expect(inputs(1)%position==5.and.inputs(1)%endfile,'unnamed cursor untouched')
print '(a,i0)','PASS: compound registry INQUIRE assertions: ',checks
contains
subroutine expect(ok,message)
logical,intent(in)::ok
character(*),intent(in)::message
checks=checks+1
if(ok)return
write(*,*) 'FAIL ',trim(message)
if(allocated(d%message))write(*,*)d%message
error stop 1
end subroutine
end program
