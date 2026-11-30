! SPDX-License-Identifier: MIT
program test_open_newunit_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_resource_t,input_unit_t,output_resource_t, &
 io_registry_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(input_resource_t)::resources(2)
 type(input_unit_t)::inputs(1)
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry,copy_registry
 character(:),allocatable::source,data
 logical::exists
 integer::checks=0,j,k,pc,s,root,statusroot
 source='program p'//nl//'integer::u,st,n,v'//nl//'logical::opened'//nl//'character(20)::name'//nl// &
 'open(newunit=u,file="source",action="read",status="old",iostat=st)'//nl// &
 'if(st/=0.or.u/=-10)error stop 1'//nl//'read(u,*,iostat=st)n'//nl// &
 'if(st/=0.or.n/=11)error stop 2'//nl//'backspace(u,iostat=st)'//nl// &
 'read(u,*,iostat=st)n'//nl//'if(st/=0.or.n/=11)error stop 3'//nl// &
 'inquire(unit=u,opened=opened)'//nl//'if(.not.opened)error stop 4'//nl// &
 'inquire(file="source",number=v)'//nl//'if(v/=u)error stop 5'//nl// &
 'inquire(unit=u,name=name)'//nl//'if(trim(name)/="source")error stop 6'//nl// &
 'close(u,iostat=st)'//nl//'if(st/=0)error stop 7'//nl//'close(u,iostat=st)'//nl// &
 'if(st/=0)error stop 8'//nl//'inquire(unit=u,opened=opened)'//nl// &
 'if(opened)error stop 9'//nl//'inquire(file="source",number=v)'//nl// &
 'if(v/=-1)error stop 10'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_read)pc=j
 enddo
 root=p%code(pc)%a;s=p%expressions(root)%symbol;statusroot=p%code(pc)%c
 call check(pc>0.and.p%code(pc)%d==1,'NEWUNIT schema')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'negative read backspace inquire close lifecycle')
 do k=1,32
  q=base
  select case(k)
  case(1);q%code(pc)%d=2
  case(2);q%code(pc)%a=0
  case(3);q%code(pc)%a=q%ne+1
  case(4);q%code(pc)%b=0
  case(5);q%code(pc)%c=root
  case(6);q%code(pc)%symbol=s
  case(7);q%code(pc)%third=1
  case(8);q%code(pc)%component=1
  case(9);q%code(pc)%generic_id=1
  case(10);q%code(pc)%format='(a)'
  case(11);q%code(pc)%advance_mode=1
  case(12);q%code(pc)%scope=q%np+1
  case(13);q%code(pc)%lexical_block=-1;q%expressions(root)%lexical_block=-1
  case(14);q%expressions(root)%parenthesized=.true.
  case(15);q%expressions(root)%left=1
  case(16);q%expressions(root)%kind=ex_literal
  case(17);q%expressions(root)%rank=1
  case(18);q%expressions(root)%real_kind=2
  case(19);q%expressions(root)%value%i=77
  case(20);q%symbols(s)%is_parameter=.true.
  case(21);q%symbols(s)%is_pointer=.true.
  case(22);q%symbols(s)%is_allocatable=.true.
  case(23);q%symbols(s)%is_optional=.true.
  case(24);q%symbols(s)%dummy_intent=1
  case(25);q%symbols(s)%scope=-1
  case(26);q%symbols(s)%is_automatic=.true.
  case(27);q%symbols(s)%length_expr=1
  case(28);q%symbols(s)%is_dummy=.true.
  case(29);q%symbols(s)%lower_expr=1
  case(30);q%expressions(statusroot)%lexical_block=1
  case(31);q%code(pc)%op=op_close_keep
  case(32);q%code(pc)%items(1)=0
  endselect
  call check(.not.valid_registry_inquire(q,q%code(pc)),'malformed NEWUNIT proof')
  d=diagnostic_t();call verify_frontend(source,q,d)
  call check(d%code/=0,'malformed NEWUNIT source binding')
  call reset();call execute_program(q,d,io_registry=registry)
  call check(d%code/=0,'malformed NEWUNIT runtime')
 enddo
 call compile('program p'//nl//'integer::u,st'//nl//'u=77'//nl// &
 'open(newunit=u,file="missing",action="read",iostat=st)'//nl// &
 'if(st/=504.or.u/=77)error stop 1'//nl// &
 'open(newunit=u,file="source",action="read",iostat=st)'//nl// &
 'if(st/=0.or.u/=-10)error stop 2'//nl//'close(u)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'failed OPEN preserves target and counter')
 call compile('program p'//nl//'integer(8)::u,v'//nl//'integer::st,n'//nl// &
 'open(newunit=u,file="source",action="read",iostat=st)'//nl// &
 'open(newunit=v,file="other",action="read",iostat=st)'//nl// &
 'if(st/=0.or.u/=-10.or.v/=-11)error stop 1'//nl// &
 'read(v,*)n'//nl//'if(n/=33)error stop 2'//nl//'close(u);close(v)'//nl// &
 'open(newunit=v,file="source",action="read",iostat=st)'//nl// &
 'if(st/=0.or.v/=-12)error stop 3'//nl//'read(v,*)n'//nl// &
 'if(n/=11)error stop 4'//nl// &
 'open(unit=u,file="other",action="read",iostat=st)'//nl// &
 'if(st/=501)error stop 5'//nl//'close(v)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'int8 unique negative handles and stale UNIT cannot reconnect')
 call compile('program p'//nl//'integer::u,v,st,n'//nl//'u=27;v=88'//nl// &
 'open(u,file="source",action="read")'//nl// &
 'open(newunit=v,file="source",action="read",iostat=st)'//nl// &
 'if(st/=506.or.v/=88)error stop 1'//nl//'read(u,*)n'//nl// &
 'if(n/=11)error stop 2'//nl//'close(u)'//nl// &
 'open(newunit=v,file="source",action="read",iostat=st)'//nl// &
 'if(st/=0.or.v/=-10)error stop 3'//nl//'close(v)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'NEWUNIT cannot steal positive connection')
 call compile('program p'//nl//'integer::u,st'//nl//'u=77'//nl// &
 'open(newunit=u,file="source",action="read",iostat=st)'//nl// &
 'if(st/=508.or.u/=77)error stop 1'//nl//'end program')
 inputs(1)=input_unit_t(unit=27,name='source',data='11'//nl)
 d=diagnostic_t();call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%connected,'legacy adapter cannot reassign resource')
 call compile('program p'//nl//'integer::u,st'//nl// &
 'open(newunit=u,file="sink",status="replace",iostat=st)'//nl// &
 'if(st/=0.or.u/=-10)error stop 1'//nl//'write(u,"(a)",iostat=st)"hello"'//nl// &
 'if(st/=0)error stop 2'//nl//'close(u)'//nl// &
 'open(newunit=u,file="sink",action="write",position="append",iostat=st)'//nl// &
 'if(st/=0.or.u/=-11)error stop 3'//nl//'write(u,"(a)")"world"'//nl//'close(u)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'negative writable resource replace and append')
 call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='hello'//nl//'world'//nl,'virtual bytes retained after close')
 call compile(mint(-10));call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'initial registry handle')
 copy_registry=registry
 call compile(mint(-11));call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'registry counter persists across executions')
 d=diagnostic_t();call execute_program(p,d,io_registry=copy_registry)
 call check(d%code==0,'copied registry preserves independent counter')
 d=diagnostic_t();call initialize_io_registry(registry,d,resources=resources,fail_allocation_at=1)
 call check(d%code/=0,'failed reinitialization injected')
 call compile(mint(-12));call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'failed initialization preserves counter')
 call compile(mint(-10));call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'successful registry initialization resets counter')
 call compile('program p'//nl//'integer::u,st'//nl//'u=77'//nl//'call attempt(u,st)'//nl// &
 'if(u/=77.or.st/=504)error stop 1'//nl//'contains'//nl//'subroutine attempt(u,st)'//nl// &
 'integer,intent(inout)::u'//nl//'integer,intent(out)::st'//nl// &
 'open(newunit=u,file="missing",action="read",iostat=st,err=100)'//nl// &
 'error stop 2'//nl//'100 return'//nl//'end subroutine'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'ERR commits IOSTAT but preserves NEWUNIT on failure')
 call compile('module m'//nl//'contains'//nl//'function acquire()result(u)'//nl// &
 'integer::u'//nl//'open(newunit=u,file="source",action="read")'//nl//'close(u)'//nl// &
 'end function'//nl//'function outer()result(u)'//nl//'integer::u'//nl// &
 'u=acquire()'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'integer::a(3),u'//nl//'a=outer()'//nl//'if(any(a/=-10))error stop 1'//nl// &
 'u=acquire()'//nl//'if(u/=-11)error stop 2'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'ordinary nested NEWUNIT and scalar broadcast once')
 do j=1,p%nc
  if(p%code(j)%op==op_open_read)pc=j
 enddo
 do k=1,3
  q=p
  select case(k)
  case(1);q%procedures(q%code(pc)%scope)%is_pure=.true.
  case(2);q%procedures(q%code(pc)%scope)%is_simple=.true.
  case(3);q%procedures(q%code(pc)%scope)%is_elemental=.true.
  endselect
  call reset();call execute_program(q,d,io_registry=registry)
  call check(d%code/=0,'NEWUNIT restricted owner runtime denial')
 enddo
 call compile('module m'//nl//'contains'//nl//'impure elemental function acquire(n)result(u)'//nl// &
 'integer,intent(in)::n'//nl//'integer::u'//nl// &
 'open(newunit=u,file="source",action="read")'//nl//'close(u)'//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'print *,acquire(1)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code/=0.and.d%message=='NEWUNIT is forbidden during constant or recursive I/O evaluation', &
 'legacy IMPURE NEWUNIT blocked in active stdout')
 call compile(mint(-10));call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'guard failure did not mint a handle')
 call compile('program p'//nl//'integer::u'//nl//'u=27'//nl// &
 'open(u,file="sink",status="replace")'//nl//'write(u,"(a)")"keep"'//nl//'close(u)'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'seed virtual output before budget failure')
 call compile('program p'//nl//'integer::u'//nl//'open(newunit=u,file="sink",status="replace")'//nl//'end program')
 call execute_program(p,d,io_registry=registry,max_steps=5_int64)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'budget failure before NEWUNIT commit')
 d=diagnostic_t();call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='keep'//nl,'budget failure preserves output bytes')
 call compile(mint(-10));call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'budget failure did not mint handle')
 call compile('program p'//nl//'integer::u,st'//nl// &
 'open(newunit=u,file="missing",action="read",iostat=st)'//nl//'print *,u'//nl//'end program')
 call reset();call execute_program(p,d,io_registry=registry)
 call check(d%code/=0.and.index(d%message,'uninitialized')>0,'failed NEWUNIT leaves undefined output undefined')
 print *,'PASS: OPEN NEWUNIT runtime checks:',checks
contains
 function mint(expected)result(text)
  integer,intent(in)::expected
  character(:),allocatable::text
  character(32)::number
  write(number,'(i0)')expected
  text='program p'//nl//'integer::u'//nl//'open(newunit=u,file="source",action="read")'//nl// &
  'if(u/='//trim(number)//')error stop 1'//nl//'close(u)'//nl//'end program'
 end function
 subroutine reset()
  resources(1)=input_resource_t(name='source',data='11'//nl//'22'//nl)
  resources(2)=input_resource_t(name='other',data='33'//nl)
  outputs(1)%name='sink';d=diagnostic_t()
  call initialize_io_registry(registry,d,resources=resources,outputs=outputs)
  call check(d%code==0,'explicit registry initialization')
 end subroutine
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d)
  if(d%code/=0)print *,d%message
  call check(d%code==0,'parse')
  call verify_frontend(text,p,d)
  if(d%code/=0)print *,d%message
  call check(d%code==0,'frontend')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(.not.ok)then
   print *,'FAIL ',checks,': ',label
   if(d%code/=0)print *,d%message
   error stop 1
  endif
 end subroutine
end program
