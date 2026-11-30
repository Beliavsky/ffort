! SPDX-License-Identifier: MIT
program test_dynamic_advance
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,validate_scalar_session_program
implicit none
character(*),parameter::nl=new_line('a')
character(*),parameter::source='program p'//nl//'character(3)::mode'//nl// &
 'mode="yes"'//nl//'write(*,"(a)",advance=trim(mode))"X"'//nl//'end program'
type(program_t)::p
type(diagnostic_t)::d
integer::checks,k,i,pc,e,a,op
checks=0
! Full metadata checks happen before output and before item evaluation.
do k=0,26
 call parse_subset(source,p,d);call require(d%code==0,'parse')
 pc=p%nc;e=p%code(pc)%advance_expr;a=p%expressions(e)%args(1)
 call require(e>0,'dynamic root')
 select case(k)
 case(1);p%code(pc)%advance_expr=-1
 case(2);p%code(pc)%advance_expr=p%ne+1
 case(3);p%code(pc)%advance_mode=1
 case(4);p%code(pc)%advance_mode=2
 case(5);deallocate(p%code(pc)%format)
 case(6);p%expressions(e)%typ=ty_integer
 case(7);p%expressions(e)%real_kind=8
 case(8);p%expressions(e)%rank=1
 case(9);p%expressions(e)%extent=1
 case(10);p%expressions(e)%dims=1
 case(11);p%expressions(e)%scope=1
 case(12);p%expressions(e)%character_len=65537
 case(13);p%expressions(e)%args(1)=e
 case(14);p%expressions(e)%args(1)=p%ne+1
 case(15);p%expressions(e)%args(1)=0
 case(16);p%expressions(e)%left=e
 case(17);p%expressions(e)%op='abs'
 case(18);p%expressions(a)%scope=1
 case(19);p%expressions(a)%typ=ty_integer
 case(20);p%expressions(a)%real_kind=8
 case(21);p%expressions(a)%character_len=65537
 case(22);p%expressions(e)%length_expr=e
 case(23);p%expressions(e)%constructor_kind_expr=e
 case(24);p%expressions(e)%intrinsic_mask=1
 case(25);p%expressions(e)%character_len=-2
 case(26);p%expressions(e)%character_len=3
 end select
 call verify_frontend(source,p,d);call require((d%code==0).eqv.(k==0),'adapter guards')
 d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
 call require((d%code==0).eqv.(k==0),'runtime guards')
end do
! No other opcode can carry this root, even if another operand is valid.
do op=1,32
 if(op==op_print)cycle
 call parse_subset(source,p,d);call require(d%code==0,'opcode parse')
 pc=p%nc;p%code(pc)%op=op
 call verify_frontend(source,p,d);call require(d%code/=0,'opcode adapter rejection')
 d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
 call require(d%code/=0,'opcode runtime rejection')
end do
! Nested constant-text traversal must not index a forged lower-bound array.
call parse_subset(source,p,d);call require(d%code==0,'nested TRIM parse')
pc=p%nc;e=p%code(pc)%advance_expr
p%ne=p%ne+1;p%expressions(p%ne)=p%expressions(e)
p%expressions(p%ne)%args=[e]
p%code(pc)%advance_expr=p%ne
if(allocated(p%expressions(e)%args))deallocate(p%expressions(e)%args)
allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=1
call require(.not.valid_advance_expression(p,p%ne,0),'nested TRIM argument lower-bound guard')
! General traversal also guards non-CHAR actual expression argument bounds.
call parse_subset('program p'//nl//'write(*,"(a)",advance=choose(abs(-1)))"X"'//nl// &
 'contains'//nl//'pure function choose(n) result(r)'//nl//'integer,intent(in)::n'//nl// &
 'character(3)::r'//nl//'r="yes"'//nl//'end function'//nl//'end program',p,d)
call require(d%code==0,'numeric actual parse')
e=0;a=0
do i=1,p%nc
 if(p%code(i)%advance_expr/=0)e=p%code(i)%advance_expr
end do
do i=1,p%ne
 if(p%expressions(i)%op=='abs')a=i
end do
call require(e>0.and.a>0,'numeric actual roots')
if(allocated(p%expressions(a)%args))deallocate(p%expressions(a)%args)
allocate(p%expressions(a)%args(0:0));p%expressions(a)%args(0)=1
call require(.not.valid_advance_expression(p,e,0),'noncharacter argument lower-bound guard')
! Public helper must reject missing storage and forged counts without indexing.
do k=1,8
 call parse_subset(source,p,d);call require(d%code==0,'storage parse')
 e=p%code(p%nc)%advance_expr
 select case(k)
 case(1);deallocate(p%symbols)
 case(2);p%ns=size(p%symbols)+1
 case(3);p%np=size(p%procedures)+1
 case(4);deallocate(p%procedures)
 case(5);p%ns=-1
 case(6);deallocate(p%expressions);allocate(p%expressions(0:10));p%ne=5;e=1
 case(7);deallocate(p%symbols);allocate(p%symbols(0:10));p%ns=1
 case(8);deallocate(p%procedures);allocate(p%procedures(0:10));p%np=1
 end select
 call require(.not.valid_advance_expression(p,e,0),'helper storage/count guard')
end do
! Depth and expanded-edge budgets reject synthetic trees before evaluation.
do k=1,2
 call parse_subset(source,p,d);call require(d%code==0,'budget parse')
 pc=p%nc;e=p%code(pc)%advance_expr
 do i=1,34
  p%ne=p%ne+1
  p%expressions(p%ne)=p%expressions(e)
  if(k==1)then
   p%expressions(p%ne)%args=[e]
  else
   p%expressions(p%ne)%kind=ex_binary;p%expressions(p%ne)%op='//'
   if(allocated(p%expressions(p%ne)%args))deallocate(p%expressions(p%ne)%args)
   p%expressions(p%ne)%left=e;p%expressions(p%ne)%right=e
  endif
  e=p%ne
  if(k==2.and.i==9)exit
 end do
 p%code(pc)%advance_expr=e
 call require(.not.valid_advance_expression(p,e,0),'bounded control tree')
 d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
 call require(d%code/=0,'bounded tree runtime')
end do
! Missing and differently bound roots must not match the original source.
do k=1,2
 call parse_subset(source,p,d);call require(d%code==0,'binding parse')
 pc=p%nc;e=p%code(pc)%advance_expr
 if(k==1)then
  p%code(pc)%advance_expr=0
 else
  p%code(pc)%advance_expr=p%expressions(e)%args(1)
 endif
 call verify_frontend(source,p,d);call require(d%code/=0,'exact control binding')
end do
call parse_subset(source,p,d);call validate_scalar_session_program(p,d)
call require(d%code/=0,'retained REPL excludes dynamic ADVANCE')
print *, 'dynamic ADVANCE checks:',checks
contains
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,label,'case',k,'diag',d%code
 if(allocated(d%message))print *,d%message
 error stop 1
end if
checks=checks+1
end subroutine
end program
