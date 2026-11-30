! SPDX-License-Identifier: MIT
program test_file_exist_frontend
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,input_resource_t,io_registry_t,initialize_io_registry,evaluate_constant
implicit none
type(program_t)::p
type(diagnostic_t)::d
type(input_resource_t)::resources(1)
type(io_registry_t)::registry
type(value_t)::v
character(*),parameter::nl=new_line('a')
character(:),allocatable::source
integer::checks,form,k,pc,e,t,j,st,owner
checks=0;resources(1)%name='a';resources(1)%data='11'//nl
do form=1,2
 if(form==1)then
  source='program p'//nl//'integer::s'//nl//'logical::tf'//nl// &
   'inquire(file="a",exist=tf,iostat=s)'//nl//'if(.not.tf.or.s/=0)error stop 1'//nl//'end program'
 else
  source='program p'//nl//'if(.not.probe())error stop 1'//nl//'contains'//nl// &
   'function probe() result(tf)'//nl//'logical::tf'//nl//'integer::s'//nl// &
   'inquire(file="a",exist=tf,iostat=s)'//nl//'end function'//nl//'end program'
 endif
 do k=0,40
  call parse_subset(source,p,d);call expect(d%code==0,'parse')
  pc=0
  do j=1,p%nc
   if(p%code(j)%op==op_inquire_exist)pc=j
  enddo
  call expect(pc>0,'opcode');e=p%code(pc)%a;t=p%code(pc)%b;st=p%code(pc)%c;owner=p%code(pc)%scope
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
  case(19);p%code(pc)%scope=p%np+1
  case(20);p%expressions(e)%rank=1
  case(21);p%expressions(e)%extent=1
  case(22);p%expressions(e)%dims=1
  case(23);p%expressions(e)%parenthesized=.true.
  case(24);p%expressions(e)%value%tag=ty_integer
  case(25);p%expressions(e)%args=[integer::]
  case(26);p%expressions(e)%left=e
  case(27);p%expressions(e)%scope=p%np+1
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
  case(39);p%symbols(p%expressions(t)%symbol)%scope=-1
  case(40);p%expressions(t)%real_kind=8
  end select
  call expect(valid_registry_inquire(p,p%code(pc)).eqv.(k==0),'canonical metadata')
  call verify_frontend(source,p,d);call expect((d%code==0).eqv.(k==0),'adapter metadata')
  d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
  call expect(d%code==0,'registry initialize')
  call execute_program(p,d,io_registry=registry,max_steps=10000_int64)
  call expect((d%code==0).eqv.(k==0),'direct runtime metadata')
 enddo
enddo
! New exception never permits function dummy/saved outputs or prohibited procedure kinds.
do k=1,6
 call parse_subset(source,p,d);call expect(d%code==0,'function guard parse')
 do j=1,p%nc
  if(p%code(j)%op==op_inquire_exist)pc=j
 enddo
 owner=p%code(pc)%scope;t=p%expressions(p%code(pc)%b)%symbol
 select case(k)
 case(1);p%symbols(t)%is_dummy=.true.
 case(2);p%symbols(t)%is_saved=.true.
 case(3);p%procedures(owner)%is_pure=.true.
 case(4);p%procedures(owner)%is_simple=.true.
 case(5);p%procedures(owner)%is_elemental=.true.
 case(6);p%symbols(p%expressions(p%code(pc)%c)%symbol)%is_dummy=.true.
 end select
 call expect(.not.valid_registry_inquire(p,p%code(pc)),'function local ownership')
 call verify_frontend(source,p,d);call expect(d%code/=0,'function adapter guards')
 d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
 call execute_program(p,d,io_registry=registry,max_steps=10000_int64)
 call expect(d%code/=0,'function runtime guards')
enddo
! Exact occurrence binding applies even if FILE and destination values coincide.
source='program p'//nl//'logical::tf'//nl//'integer::s'//nl// &
 'inquire(file="a",exist=tf,iostat=s)'//nl//'inquire(file="a",exist=tf,iostat=s)'//nl//'end program'
do k=1,3
 call parse_subset(source,p,d);call expect(d%code==0,'occurrence parse')
 select case(k)
 case(1);p%code(1)%a=p%code(2)%a
 case(2);p%code(1)%b=p%code(2)%b
 case(3);p%code(1)%c=p%code(2)%c
 end select
 call expect(valid_registry_inquire(p,p%code(1)),'occurrence canonical')
 call verify_frontend(source,p,d);call expect(d%code/=0,'occurrence guard')
enddo
! Function chains may query; metadata inquiries must not execute the undefined FILE body.
source='program p'//nl//'integer::k'//nl//'if(.not.outer())error stop 1'//nl// &
 'k=kind(broken())'//nl//'if(k/=4)error stop 2'//nl// &
 'k=storage_size(broken())'//nl//'if(k/=32)error stop 3'//nl//'contains'//nl// &
 'function outer() result(tf)'//nl//'logical::tf'//nl//'tf=probe()'//nl//'end function'//nl// &
 'function probe() result(tf)'//nl//'logical::tf'//nl// &
 'inquire(file="a",exist=tf)'//nl//'end function'//nl// &
 'function broken() result(tf)'//nl//'logical::tf'//nl//'character(8)::f'//nl// &
 'inquire(file=f,exist=tf)'//nl//'end function'//nl//'end program'
call parse_subset(source,p,d);call expect(d%code==0,'query chains parse')
call verify_frontend(source,p,d);call expect(d%code==0,'query chains adapter')
d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources)
call execute_program(p,d,io_registry=registry,max_steps=10000_int64)
call expect(d%code==0,'query chain metadata no evaluation')
do j=1,p%ne
 if(p%expressions(j)%kind/=ex_user_call)cycle
 d=diagnostic_t();call evaluate_constant(p,j,v,d)
 call expect(d%code/=0,'query call not constant')
enddo
print '(a,i0)','FILE EXIST frontend checks: ',checks
contains
subroutine expect(condition,label)
 logical,intent(in)::condition
 character(*),intent(in)::label
 checks=checks+1
 if(.not.condition)then
  print *,label,' form=',form,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
end subroutine
end program
