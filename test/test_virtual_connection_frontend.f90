! SPDX-License-Identifier: MIT
program test_virtual_connection_frontend
use,intrinsic::iso_fortran_env,only:int64
use fi_runtime,only:execute_program,input_resource_t,io_registry_t,initialize_io_registry
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
implicit none
type(program_t)::p,q
type(input_resource_t)::resources(1)
type(io_registry_t)::registry
type(diagnostic_t)::d
character(*),parameter::nl=new_line('a')
character(:),allocatable::source
integer::checks,form,k,pc,e,j,s
checks=0
resources(1)%name="a";resources(1)%data="11"//nl
do form=1,2
 if(form==1)then
  source='program p'//nl//'integer::u,s'//nl//'u=27'//nl// &
   'open(unit=u,file="a",action="read",status="old",iostat=s)'//nl//'end program'
 else
  source='program p'//nl//'integer::u,s'//nl//'u=27'//nl// &
   'close(unit=u,status="keep",iostat=s)'//nl//'end program'
 endif
 do k=0,35
  call parse_subset(source,p,d);call expect(d%code==0,'parse')
  pc=0
  do j=1,p%nc
   if(p%code(j)%op==op_open_read.or.p%code(j)%op==op_close_keep)pc=j
  enddo
  call expect(pc>0,'opcode');e=p%code(pc)%a
  select case(k)
  case(1);p%code(pc)%a=0
  case(2);p%code(pc)%a=p%ne+1
  case(3);p%code(pc)%c=p%ne+1
  case(4);p%code(pc)%symbol=1
  case(5);p%code(pc)%d=2
  case(6);p%code(pc)%third=1
  case(7);p%code(pc)%target=1
  case(8);p%code(pc)%component=1
  case(9);p%code(pc)%generic_id=1
  case(10);p%code(pc)%bound_type=1
  case(11);p%code(pc)%bound_binding=1
  case(12);p%code(pc)%format_expr=1
  case(13);p%code(pc)%advance_expr=1
  case(14);p%code(pc)%advance_mode=1
  case(15);p%code(pc)%construct_name='bad'
  case(16);p%code(pc)%format='(a)'
  case(17);deallocate(p%code(pc)%items)
  case(18);p%code(pc)%items=[0]
  case(19);p%code(pc)%scope=1
  case(20);p%expressions(e)%rank=1
  case(21);p%expressions(e)%extent=1
  case(22);p%expressions(e)%dims=1
  case(23);p%expressions(e)%parenthesized=.true.
  case(24);p%expressions(e)%value%tag=ty_integer
  case(25);p%expressions(e)%args=[integer::]
  case(26);p%expressions(e)%left=e
  case(27);p%expressions(e)%scope=1
  case(28);p%expressions(p%code(pc)%c)%typ=ty_real
  case(29);p%expressions(p%code(pc)%c)%rank=1
  case(30);p%symbols(p%expressions(p%code(pc)%c)%symbol)%is_parameter=.true.
  case(31);p%symbols(p%expressions(p%code(pc)%c)%symbol)%dummy_intent=1
  case(32);p%expressions(p%code(pc)%items(1))%value%s='write'
  case(33);p%code(pc)%items=[p%code(pc)%items,0]
  case(34)
   j=p%code(pc)%items(1)
   p%expressions(j)%value%s=repeat(' ',65537);p%expressions(j)%character_len=65537
   if(form==1)then
    p%expressions(j)%value%s(1:4)='read'
   else
    p%expressions(j)%value%s(1:4)='keep'
   endif
  case(35)
   deallocate(p%code(pc)%items);allocate(p%code(pc)%items(0:1));p%code(pc)%items=0
  end select
  call expect(valid_registry_inquire(p,p%code(pc)).eqv.(k==0),'canonical metadata')
  call verify_frontend(source,p,d);call expect((d%code==0).eqv.(k==0),'adapter metadata')
  d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
  call expect(d%code==0,'registry initialization')
  call execute_program(p,d,io_registry=registry,max_steps=10000_int64)
  call expect((d%code==0).eqv.(k==0),'runtime canonical metadata')
  call parse_subset('program q'//nl//'logical::opened'//nl// &
   'inquire(unit=27,opened=opened)'//nl//'if(opened.neqv.'// &
   merge('.true. ','.false.',form==1.and.k==0)//')error stop 1'//nl//'end program',q,d)
  call expect(d%code==0,'registry probe parse')
  call execute_program(q,d,io_registry=registry,max_steps=10000_int64)
  call expect(d%code==0,'registry state after canonical rejection')
 enddo
enddo
! Same-valued controls from other source occurrences are not interchangeable.
source='program p'//nl//'integer::s'//nl// &
 'open(unit=27,file="a",action="read",status="old",iostat=s)'//nl// &
 'open(unit=27,file="a",action="read",status="old",iostat=s)'//nl//'end program'
do k=1,5
 call parse_subset(source,p,d);call expect(d%code==0,'occurrence parse')
 select case(k)
 case(1);p%code(1)%a=p%code(2)%a
 case(2);p%code(1)%b=p%code(2)%b
 case(3);p%code(1)%c=p%code(2)%c
 case(4);p%code(1)%items(1)=p%code(2)%items(1)
 case(5);p%code(1)%items(2)=p%code(2)%items(2)
 end select
 call expect(valid_registry_inquire(p,p%code(1)),'same-value canonical')
 call verify_frontend(source,p,d);call expect(d%code/=0,'occurrence rejection')
enddo
source='program p'//nl//'integer::s'//nl// &
 'character(6),parameter::a="READ",b="OLD",c="KEEP"'//nl// &
 'open(27,file="a",action=a,status=b,iostat=s)'//nl//'close(27,status=c)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'named constant parse')
call verify_frontend(source,p,d);call expect(d%code==0,'named constant adapter')
! Cache retaining valid selector text but differing from source initializer.
do s=1,p%ns
 if(p%symbols(s)%name/='a')cycle
 p%symbols(s)%constant_value%s='read  '
enddo
do j=1,p%nc
 if(p%code(j)%op==op_open_read)call expect(.not.valid_registry_inquire(p,p%code(j)),'cache metadata proof')
enddo
call verify_frontend(source,p,d);call expect(d%code/=0,'constant cache identity')
source='program p'//nl//'integer::s'//nl// &
 'character(4),parameter::a="read",b=a,c="old"'//nl// &
 'open(27,file="a",action=b,status=c,iostat=s)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'parameter alias parse')
call verify_frontend(source,p,d);call expect(d%code==0,'parameter alias adapter')

! Negative/oversized symbol scopes cannot validate against a matching forged initializer.
do k=1,2
 call parse_subset(source,p,d);call expect(d%code==0,'scope proof parse')
 do j=1,p%nc
  if(p%code(j)%op/=op_open_read)cycle
  pc=j;s=p%expressions(p%code(pc)%items(1))%symbol
 enddo
 p%symbols(s)%scope=merge(-1,p%np+1,k==1)
 p%expressions(p%symbols(s)%initializer_expr)%scope=p%symbols(s)%scope
 call expect(.not.valid_registry_inquire(p,p%code(pc)),'parameter scope guard')
enddo
source='module m'//nl//'character(6),parameter::a="read",b=a,c="old"'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::s'//nl// &
 'open(27,file="a",action=b,status=c,iostat=s)'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'module parameter alias parse')
call verify_frontend(source,p,d);call expect(d%code==0,'module parameter alias adapter')
source='program p'//nl//'use,intrinsic::iso_fortran_env,only:output_unit'//nl// &
 'integer,parameter::u=27'//nl//'integer::s'//nl// &
 'open(u,file="a",action="read",status="old",iostat=s)'//nl//'if(s/=0)error stop 1'//nl// &
 'close(u,iostat=s)'//nl//'if(s/=0)error stop 2'//nl// &
 'close(output_unit,iostat=s)'//nl//'if(s/=501)error stop 3'//nl// &
 'open(output_unit,file="a",action="read",status="old",iostat=s)'//nl// &
 'if(s/=501)error stop 4'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'UNIT parameter parse')
call verify_frontend(source,p,d);call expect(d%code==0,'UNIT parameter adapter')
d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
call execute_program(p,d,io_registry=registry,max_steps=10000_int64)
call expect(d%code==0,'UNIT parameter runtime and reserved guard')
source='program p'//nl//'integer::open,close'//nl//'open=1;close=2'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'contextual names parse')
call verify_frontend(source,p,d);call expect(d%code==0,'contextual names adapter')
source='program p'//nl//'integer::i'//nl//'do i=1,2'//nl//'close(27,iostat=i)'//nl// &
 'enddo'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code/=0,'active counter rejection')
source='program p'//nl//'close(27,status="keep")'//nl//'end program'
do k=1,8
 call parse_subset(source,p,d);call expect(d%code==0,'container parse')
 pc=1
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
enddo
print '(a,i0)', 'virtual connection frontend checks: ',checks
contains
subroutine expect(condition,label)
 logical,intent(in)::condition
 character(*),intent(in)::label
 checks=checks+1
 if(.not.condition)then
  print *,trim(label),' form=',form,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
end subroutine
end program
