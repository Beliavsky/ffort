! SPDX-License-Identifier: MIT
program test_continue_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,validate_scalar_session_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p,q
 type(diagnostic_t)::d
 integer::checks=0,j,pc,k
 source='program p'//nl//'integer::i,x'//nl//'x=0'//nl//'continue'//nl//'do i=1,3'//nl// &
  'if(i==2)then'//nl//'continue'//nl//'else'//nl//'x=x+1'//nl//'end if'//nl// &
  'continue'//nl//'end do'//nl//'if(x/=2)error stop 1'//nl//'if(f()/=7)error stop 2'//nl// &
  'contains'//nl//'pure integer function f()'//nl//'continue'//nl//'f=7'//nl//'end function'//nl//'end program'
 call parse_subset(source,p,d);call check(d%code==0,'parse CONTINUE nested and pure')
 call verify_frontend(source,p,d);call check(d%code==0,'bind CONTINUE nested and pure')
 call execute_program(p,d);call check(d%code==0,'CONTINUE is no-op, not CYCLE')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_continue.and.pc==0)pc=j
 enddo
 call check(pc>0,'CONTINUE opcode exists')
 do k=1,25
  q=p
  associate(x=>q%code(pc))
  select case(k)
  case(1);x%a=1
  case(2);x%b=1
  case(3);x%c=1
  case(4);x%d=1
  case(5);x%target=1
  case(6);x%symbol=1
  case(7);x%component=1
  case(8);x%generic_id=1
  case(9);x%third=1
  case(10);x%bound_type=1
  case(11);x%bound_binding=1
  case(12);x%items=[1]
  case(13);x%format=''
  case(14);x%format_expr=1
  case(15);x%advance_expr=1
  case(16);x%advance_mode=1
  case(17);x%err_expr=1
  case(18);x%err_target=1
  case(19);x%statement_label=100000
  case(20);x%construct_name='forged'
  case(21);x%scope=-1
  case(22);x%lexical_block=-1
  case(23);x%line=0
  case(24);x%column=0
  case(25);x%items=[integer::]
  end select
  call check(.not.valid_continue(x),'CONTINUE strict empty schema')
  end associate
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects CONTINUE mutation')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'frontend rejects CONTINUE mutation')
 enddo
 q=p;q%code(pc)%line=q%code(pc)%line+1
 d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'CONTINUE source occurrence forged')
 d=diagnostic_t();call parse_subset('program p'//nl//'continue'//nl//'end program',q,d)
 call check(d%code==0,'minimal CONTINUE parses')
 call validate_scalar_session_program(q,d);call check(d%code==0,'CONTINUE accepted in canonical session')
 call execute_program(q,d,max_steps=0_int64);call check(d%code/=0,'CONTINUE consumes budget')
 d=diagnostic_t();call execute_program(q,d,max_steps=1_int64);call check(d%code==0,'one CONTINUE takes one step')
 do k=1,4
  select case(k)
  case(1);source='90 continue'
  case(2);source='named: continue'
  case(3);source='continue 1'
  case(4);source='continue (1)'
  end select
  d=diagnostic_t();call parse_subset('program p'//nl//source//nl//'end program',q,d)
  call check(d%code/=0,'reject unsupported CONTINUE spelling')
 enddo
 print *, 'PASS: CONTINUE native checks:',checks
contains
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *, 'FAIL: ',label,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
