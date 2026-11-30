! SPDX-License-Identifier: MIT
program test_instruction_capacity_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base,empty
 type(diagnostic_t)::d
 type(instruction_t),allocatable::compact(:)
 character(:),allocatable::source
 integer::checks=0,j,k,pc
 call check(max_instructions==32768,'bounded instruction capacity32768')
 call check(max_blocks==4000.and.max_expressions==131072.and.max_array_elements==1000000, &
  'block and array limits unchanged; expression cap independently pinned')
 call compile('program p'//nl//'continue'//nl//'end program')
 base=p
 q=base;q%nc=max_instructions
 deallocate(q%code);allocate(q%code(max_instructions))
 q%code(:)=base%code(1)
 call check(size(q%code)==max_instructions,'explicit backing at bounded capacity')
 d=diagnostic_t();call execute_program(q,d,max_steps=int(max_instructions+100,int64))
 call check(d%code==0,'runtime executes exact instruction cap')
 d=diagnostic_t();call execute_program(q,d,max_steps=16_int64)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'instruction cap does not bypass execution budget')
 d=diagnostic_t();call execute_program(q,d,max_steps=int(max_instructions+100,int64))
 call check(d%code==0,'fresh execution recovers after budget failure')
 q=base;compact=q%code(:q%nc);call move_alloc(compact,q%code)
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code==0,'compact active instruction table remains valid')
 do k=1,7
  q=base
  select case(k)
  case(1);q%nc=-1
  case(2);q%nc=max_instructions+1
  case(3);deallocate(q%code);allocate(q%code(0))
  case(4);deallocate(q%code);allocate(q%code(max_instructions+1))
  case(5);deallocate(q%code);allocate(q%code(0:max_instructions-1))
  case(6);deallocate(q%code)
  case(7);deallocate(q%code);allocate(q%code(2:max_instructions+1))
  end select
  d=diagnostic_t();call execute_program(q,d)
  call check(d%code/=0,'malformed instruction storage rejected before execution')
  call check(.not.valid_open_error_metadata(q),'ERR proof rejects malformed instruction table')
  call check(.not.valid_allocation_group(q,1),'allocation proof safely rejects malformed table')
 enddo
 call check(valid_open_error_metadata(empty),'zero-code ERR proof retains empty API contract')
 allocate(empty%code(max_instructions+1))
 call check(.not.valid_open_error_metadata(empty),'empty count cannot hide oversized code backing')
 source='program p'//nl//'integer::i,s'//nl//'integer,allocatable::a(:),b(:)'//nl// &
 repeat('continue'//nl,8100)//'s=0'//nl//'do i=1,3'//nl//'s=s+i'//nl//'end do'//nl// &
 'if(s/=6)error stop 1'//nl//'allocate(a(2),b(2))'//nl//'a=3'//nl//'b=4'//nl// &
 'if(sum(a)+sum(b)/=14)error stop 2'//nl//'deallocate(a,b)'//nl//'end program'
 call compile(source)
 call check(p%nc>8000.and.p%nc<max_instructions,'real source crosses old instruction boundary')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_allocate.and.p%code(j)%d==1)pc=j
 enddo
 call check(pc>8000.and.valid_allocation_group(p,pc),'high instruction allocation group proof')
 d=diagnostic_t();call execute_program(p,d)
 call check(d%code==0,'high-PC DO branch and allocation groups execute')
 do k=1,2
  q=p;deallocate(q%code)
  if(k==1)then
   allocate(q%code(0:max_instructions-1));q%code(0:p%nc-1)=p%code(:p%nc)
  else
   allocate(q%code(max_instructions+1));q%code(:p%nc)=p%code(:p%nc)
  endif
  call check(.not.valid_allocation_group(q,pc),'valid allocation group rejects forged backing bounds')
  d=diagnostic_t();call execute_program(q,d)
  call check(d%code/=0,'allocation backing rejection precedes executable effects')
 enddo
 q=p
 do j=1,q%nc
  if(q%code(j)%op==op_branch)then
   q%code(j)%target=max_instructions+1
   exit
  endif
 enddo
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'out-of-program high branch target rejected')
 source='module m'//nl//'contains'//nl//'recursive function f(n) result(r)'//nl// &
 'integer,intent(in)::n'//nl//'integer::r'//nl//'r=0'//nl//'if(n>0)r=1+f(n-1)'//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::r'//nl// &
 repeat('continue'//nl,8100)//'r=f(6)'//nl//'if(r/=6)error stop 1'//nl//'end program'
 call compile(source);d=diagnostic_t();call execute_program(p,d)
 call check(d%code==0,'recursive frames use large instruction heap state')
 print *,'PASS: instruction capacity runtime checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'capacity fixture parses')
 call verify_frontend(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'capacity fixture independently binds')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,'FAIL ',checks,': ',label
 if(allocated(d%message))print *,d%message
 stop 1
 endif
 end subroutine
end program
