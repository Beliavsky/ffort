! SPDX-License-Identifier: MIT
program test_registry_inquire
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,input_unit_t,validate_scalar_session_program
implicit none
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::returned
type(input_unit_t)::inputs(2)
character(*),parameter::nl=new_line('a')
character(:),allocatable::source
integer::checks,form,k,pc,e,t,j,st
checks=0
inputs(1)=input_unit_t(unit=27,position=5,endfile=.true.,data='abcd',name='a ')
inputs(2)=input_unit_t(unit=28,position=1,endfile=.false.,data='xyz',name='b')
do form=1,2
 if(form==1)then
  source='program p'//nl//'integer::n,s'//nl//'character(2)::f'//nl//'f="a"'//nl// &
   'inquire(file=f,number=n,iostat=s)'//nl//'if(n/=27.or.s/=0)error stop 1'//nl//'end program'
 else
  source='program p'//nl//'integer::u,s'//nl//'logical::opened'//nl//'u=27'//nl// &
   'inquire(unit=u,opened=opened,iostat=s)'//nl//'if(.not.opened.or.s/=0)error stop 1'//nl//'end program'
 endif
 do k=0,38
  call parse_subset(source,p,d);call expect(d%code==0,'parse')
  pc=0
  do j=1,p%nc
   if(p%code(j)%op==op_inquire_file.or.p%code(j)%op==op_inquire_opened)pc=j
  end do
  call expect(pc>0,'opcode')
  e=p%code(pc)%a;t=p%code(pc)%b;st=p%code(pc)%c
  select case(k)
  case(1);p%code(pc)%a=0
  case(2);p%code(pc)%b=0
  case(3);p%code(pc)%a=p%ne+1
  case(4);p%code(pc)%c=p%ne+1
  case(5);p%code(pc)%symbol=1
  case(6);p%code(pc)%d=1
  case(7);p%code(pc)%third=1
  case(8);p%code(pc)%target=1
  case(9);p%code(pc)%component=1
  case(10);p%code(pc)%generic_id=1
  case(11);p%code(pc)%bound_type=1
  case(12);p%code(pc)%bound_binding=1
  case(13);p%code(pc)%format_expr=1
  case(14);p%code(pc)%advance_expr=1
  case(15);p%code(pc)%advance_mode=1
  case(16);p%code(pc)%construct_name='bad'
  case(17);p%code(pc)%format='(a)'
  case(18);p%code(pc)%items=[integer::]
  case(19);p%code(pc)%scope=1
  case(20);p%expressions(e)%rank=1
  case(21);p%expressions(e)%extent=1
  case(22);p%expressions(e)%dims=1
  case(23);p%expressions(e)%parenthesized=.true.
  case(24);p%expressions(e)%value%tag=ty_integer
  case(25);p%expressions(e)%args=[integer::]
  case(26);p%expressions(e)%left=e
  case(27);p%expressions(e)%scope=1
  case(28);p%expressions(t)%typ=ty_real
  case(29);p%expressions(t)%rank=1
  case(30);p%expressions(t)%parenthesized=.true.
  case(31);p%symbols(p%expressions(t)%symbol)%is_parameter=.true.
  case(32);p%symbols(p%expressions(t)%symbol)%dummy_intent=1
  case(33);p%symbols(p%expressions(t)%symbol)%is_pointer=.true.
  case(34);p%expressions(st)%rank=1
  case(35);p%expressions(st)%real_kind=16
  case(36);p%expressions(st)%typ=ty_logical
  case(37);p%expressions(st)%length_expr=1
  case(38);p%code(pc)%c=p%code(pc)%b
  end select
  call expect(valid_registry_inquire(p,p%code(pc)).eqv.(k==0),'public metadata')
  call verify_frontend(source,p,d);call expect((d%code==0).eqv.(k==0),'adapter')
  d=diagnostic_t();call execute_program(p,d,input_units=inputs,max_steps=10000_int64)
  call expect((d%code==0).eqv.(k==0),'runtime')
  call expect(inputs(1)%position==5.and.inputs(1)%endfile.and.inputs(1)%name=='a '.and. &
    inputs(1)%data=='abcd'.and.inputs(2)%position==1.and..not.inputs(2)%endfile,'registry untouched')
 end do
end do
! Direct malformed public containers fail without indexing them.
do k=1,8
 call parse_subset(source,p,d);call expect(d%code==0,'container parse')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_inquire_opened)pc=j
 end do
 select case(k)
 case(1);deallocate(p%expressions)
 case(2);deallocate(p%symbols)
 case(3);deallocate(p%procedures)
 case(4);p%ne=size(p%expressions)+1
 case(5);p%ns=size(p%symbols)+1
 case(6);deallocate(p%expressions);allocate(p%expressions(0:10));p%ne=5
 case(7);deallocate(p%symbols);allocate(p%symbols(0:10));p%ns=2
 case(8);deallocate(p%procedures);allocate(p%procedures(0:10));p%np=1
 end select
 call expect(.not.valid_registry_inquire(p,p%code(pc)),'container guard')
end do
! Operational status only commits IOSTAT; old primary values survive.
source='program p'//nl//'integer(8)::n,s,u'//nl//'logical::o'//nl// &
 'n=99;o=.true.;u=-1'//nl//'inquire(unit=u,opened=o,iostat=u)'//nl// &
 'if(u/=501.or..not.o)error stop 1'//nl//'inquire(file="",number=n,iostat=s)'//nl// &
 'if(s/=502.or.n/=99)error stop 2'//nl//'inquire(file="a",number=n,iostat=s)'//nl// &
 'if(s/=503.or.n/=99)error stop 3'//nl//'end program'
inputs(2)%name='a'
call parse_subset(source,p,d);call expect(d%code==0,'status parse')
call verify_frontend(source,p,d);call expect(d%code==0,'status adapter')
call execute_program(p,d,input_units=inputs,max_steps=10000_int64);call expect(d%code==0,'status retained outputs')
call validate_scalar_session_program(p,d);call expect(d%code/=0,'retained REPL unchanged')
! Fatal inquiry as the final function instruction must not enter result copyback.
source='program p'//nl//'contains'//nl//'impure elemental function probe() result(r)'//nl// &
 'integer::r,n'//nl//'r=77'//nl//'inquire(file="",number=n)'//nl//'end function'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'final fatal parse')
call verify_frontend(source,p,d);call expect(d%code==0,'final fatal adapter')
call execute_program(p,d,procedure_index=1,procedure_value=returned,max_steps=10000_int64)
call expect(d%code/=0,'final fatal diagnostic')
call expect(returned%tag==0,'fatal final instruction skips result copyback')
print *, 'registry inquiry checks:',checks
contains
subroutine expect(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,label,form,k,d%code
 if(allocated(d%message))print *,d%message
 error stop 1
endif
checks=checks+1
end subroutine
end program
