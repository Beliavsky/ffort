! SPDX-License-Identifier: MIT
program test_function_open_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t,output_resource_t,io_registry_t, &
 initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(value_t)::v,noargs(0)
 type(input_unit_t)::inputs(1)
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 character(:),allocatable::source,data,control
 logical::exists
 integer::checks=0,j,k,pc,f,root,parent,unitroot,statusroot
 source='module m'//nl//'contains'//nl// &
 'function finish() result(r)'//nl//'integer::r,u'//nl//'u=7'//nl// &
 'open(u,file="source",action="read",status="old",iostat=r)'//nl//'end function'//nl// &
 'function outer() result(r)'//nl//'integer::r'//nl//'r=finish()'//nl//'end function'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::r'//nl// &
 'r=outer()'//nl//'if(r/=0)error stop 1'//nl//'r=finish()'//nl// &
 'if(r/=0)error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0;f=0;root=0;parent=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_read)pc=j
 enddo
 f=p%code(pc)%scope;unitroot=p%code(pc)%a;statusroot=p%code(pc)%c
 do j=1,p%np
  if(trim(p%procedures(j)%name)=='outer')parent=j
 enddo
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%scope==0)root=j
 enddo
 call reset()
 call execute_program(p,d,input_units=inputs)
 call check(d%code==0,'ordinary and nested repeated OPEN')
 call check(inputs(1)%connected,'OPEN connects authorized caller input')
 call check(inputs(1)%data=='first'//nl//'second'//nl,'OPEN preserves supplied bytes')
 do k=1,33
  q=base
  select case(k)
  case(1);q%code(pc)%a=0
  case(2);q%code(pc)%a=q%ne+1
  case(3);q%code(pc)%b=0
  case(4);q%code(pc)%c=q%ne+1
  case(5);q%code(pc)%symbol=1
  case(6);q%code(pc)%d=2
  case(7);q%code(pc)%third=1
  case(8);q%code(pc)%target=1
  case(9);q%code(pc)%component=1
  case(10);q%code(pc)%generic_id=1
  case(11);q%code(pc)%bound_type=1
  case(12);q%code(pc)%bound_binding=1
  case(13);q%code(pc)%advance_mode=1
  case(14);q%code(pc)%format='(a)'
  case(15);q%code(pc)%items(1)=0
  case(16);q%code(pc)%items(1)=q%ne+1
  case(17);q%procedures(f)%is_pure=.true.
  case(18);q%procedures(f)%is_simple=.true.
  case(19);q%procedures(f)%is_elemental=.true.
  case(20);q%expressions(q%code(pc)%items(1))%value%s='write'
  case(21);q%code(pc)%err_expr=unitroot
  case(22);q%code(pc)%construct_name='bad'
  case(23);q%code(pc)%format_expr=unitroot
  case(24);q%code(pc)%scope=q%np+1
  case(25);q%code(pc)%statement_label=10
  case(26);q%code(pc)%err_target=pc+1
  case(27);deallocate(q%code(pc)%items)
  case(28);q%code(pc)%items=[base%code(pc)%items(1)]
  case(29);q%expressions(unitroot)%typ=ty_real
  case(30);q%expressions(unitroot)%scope=0
  case(31);q%symbols(q%expressions(statusroot)%symbol)%scope=0
  case(32);q%symbols(q%expressions(statusroot)%symbol)%scope=-1
  case(33);q%symbols(q%expressions(statusroot)%symbol)%is_saved=.true.
  end select
  call check(.not.valid_registry_inquire(q,q%code(pc)),'malformed OPEN proof')
  call reset();call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'malformed OPEN runtime')
  call check(.not.inputs(1)%connected.and.inputs(1)%position==1,'malformed OPEN leaves connection')
 enddo
 do k=1,3
  q=base
  select case(k)
  case(1);q%procedures(parent)%is_pure=.true.
  case(2);q%procedures(parent)%is_simple=.true.
  case(3);q%procedures(parent)%is_elemental=.true.;q%procedures(parent)%has_impure_prefix=.true.
  end select
  call reset()
  call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
   call_stack=[parent],input_units=inputs)
  call check(d%code/=0.and.index(d%message,'external OPEN is forbidden below PURE, SIMPLE or ELEMENTAL')>0, &
   'restricted active ancestry diagnostic')
  call check(.not.inputs(1)%connected,'ancestry rejection leaves connection')
 enddo
 call reset()
 call execute_program(base,d,constant_index=root,constant_value=v,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'module function call is not a constant expression')>0, &
  'constant evaluator rejects call before OPEN')
 call check(.not.inputs(1)%connected,'constant rejection leaves connection')
 call reset()
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
  io_in_progress=.true.,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'recursive I/O through an ordinary OPEN function')>0, &
  'stdout-active ordinary OPEN rejected')
 call check(.not.inputs(1)%connected,'reentrant rejection leaves connection')
 q=base;q%procedures(f)%is_elemental=.true.;q%procedures(f)%has_impure_prefix=.true.
 call reset()
 call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==0.and.inputs(1)%connected,'legacy direct IMPURE ELEMENTAL OPEN retained')
 call reset()
 call execute_program(q,d,procedure_index=parent,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'external OPEN is forbidden below PURE, SIMPLE or ELEMENTAL')>0, &
  'ordinary wrapper cannot reach ELEMENTAL OPEN')
 call check(.not.inputs(1)%connected,'reverse ancestry rejection leaves connection')
 call reset()
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
  max_steps=16_int64,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'step exhaustion before OPEN commit')
 call check(.not.inputs(1)%connected.and.inputs(1)%position==1,'budget failure preserves connection and cursor')
 ! Literal invalid UNIT uses existing operational IOSTAT, not a host unit.
 do k=1,3
  q=base
  do j=1,q%nc
   if(q%code(j)%scope/=f.or.q%code(j)%op/=op_assign)cycle
   if(q%code(j)%symbol/=q%expressions(unitroot)%symbol)cycle
   select case(k)
   case(1);q%expressions(q%code(j)%a)%value%i=0
   case(2);q%expressions(q%code(j)%a)%value%i=-1
   case(3);q%expressions(q%code(j)%a)%value%i=6
   end select
  enddo
  call reset()
  call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
  call check(d%code==0.and.v%i==501,'invalid UNIT operational status501')
  call check(.not.inputs(1)%connected,'invalid UNIT preserves authorized connection')
 enddo
 call reset();inputs(1)%name='other'
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==504.and..not.inputs(1)%connected,'missing named authority status504; no host lookup')
 call reset();inputs(1)%connected=.true.;inputs(1)%position=7
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==0.and.inputs(1)%position==7,'repeated read OPEN preserves cursor')
 ! Writable authority remains separate from named input capability.
 call compile('module m'//nl//'contains'//nl//'function replace_it() result(r)'//nl// &
 'integer::r,u'//nl//'u=7'//nl//'open(u,file="sink",action="write",status="replace",iostat=r)'//nl// &
 'end function'//nl//'function append_it() result(r)'//nl//'integer::r,u'//nl//'u=7'//nl// &
 'open(u,file="sink",action="write",position="append",iostat=r)'//nl//'end function'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::u,r'//nl//'u=7'//nl// &
 'r=replace_it()'//nl//'if(r/=0)error stop 1'//nl//'write(u,"(a)")"before"'//nl//'close(u)'//nl// &
 'r=append_it()'//nl//'if(r/=0)error stop 2'//nl//'write(u,"(a)")"after"'//nl//'close(u)'//nl//'end program')
 f=0
 do j=1,p%np
  if(p%procedures(j)%name=='replace_it')f=j
 enddo
 outputs(1)%name='sink';d=diagnostic_t();call initialize_io_registry(registry,d,outputs=outputs)
 call check(d%code==0,'authorized output registry')
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'ordinary REPLACE and APPEND')
 call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='before'//nl//'after'//nl,'APPEND preserves prior authorized bytes')
 d=diagnostic_t();call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
  max_steps=16_int64,io_registry=registry)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'REPLACE budget fails before commit')
 d=diagnostic_t();call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.data=='before'//nl//'after'//nl,'failed REPLACE preserves resource bytes')
 d=diagnostic_t();call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs,io_registry=registry)
 call check(d%code==0.and.v%i==0,'successful ordinary REPLACE')
 call get_output_resource(registry,'sink',data,exists,d)
 call check(d%code==0.and.exists.and.len(data)==0,'successful REPLACE truncates only authorized resource')
 call reset();inputs(1)%name='sink'
 call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==509,'read-only named resource cannot gain WRITE authority')
 call check(inputs(1)%data=='first'//nl//'second'//nl.and..not.inputs(1)%connected,'denied WRITE preserves input')
 ! Existing forward ERR is operational only and remains legal in flat owner.
 call compile('module m'//nl//'contains'//nl//'function attempt() result(r)'//nl// &
 'integer::r,u,st'//nl//'u=7'//nl//'r=0'//nl// &
 'open(u,file="missing",action="read",status="old",iostat=r,err=10)'//nl// &
 'r=99'//nl//'10 return'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::r'//nl//'r=attempt()'//nl// &
 'if(r/=504)error stop 1'//nl//'end program')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and..not.inputs(1)%connected,'missing authority operational ERR branches without connection')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_read)pc=j
 enddo
 f=p%code(pc)%scope
 call reset();call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
  io_in_progress=.true.,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'recursive I/O through an ordinary OPEN function')>0, &
  'ERR cannot intercept reentrant OPEN denial')
 call check(.not.inputs(1)%connected,'reentrant ERR guard preserves connection')
 q=p;q%procedures(f)%is_pure=.true.
 call reset();call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'invalid virtual OPEN/CLOSE metadata')>0, &
  'ERR cannot intercept PURE owner rejection')
 call check(.not.inputs(1)%connected,'PURE ERR rejection preserves connection')
 q=p;q%code(pc)%d=2
 call reset();call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'invalid virtual OPEN/CLOSE metadata')>0, &
  'ERR cannot intercept malformed OPEN metadata')
 call reset();call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs, &
  max_steps=16_int64,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'ERR cannot intercept budget exhaustion')
 call check(.not.inputs(1)%connected,'budget ERR rejection preserves connection')
 ! UNIT aliases IOSTAT safely because the unit is sampled before commit.
 call compile('module m'//nl//'contains'//nl//'function begin_it() result(r)'//nl// &
 'integer::r,u'//nl//'u=7'//nl//'open(u,file="source",action="read",status="old",iostat=u)'//nl// &
 'r=u'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::r'//nl// &
 'r=begin_it()'//nl//'if(r/=0)error stop 1'//nl//'end program')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%connected,'UNIT IOSTAT alias snapshots original unit')
 call compile('module m'//nl//'integer::ticks(1)=0'//nl//'contains'//nl// &
 'recursive function begin_it(n) result(r)'//nl//'integer,intent(in)::n'//nl//'integer::r,u,tmp'//nl// &
 'if(n>0)tmp=begin_it(n-1)'//nl//'u=7'//nl// &
 'open(u,file="source",action="read",status="old",iostat=r)'//nl// &
 'ticks(1)=ticks(1)+1'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::a(3)'//nl//'a=begin_it(2)'//nl// &
 'if(any(a/=0).or.ticks(1)/=3)error stop 1'//nl//'end program')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%connected,'recursive opener shares connection; scalar broadcast once')
 call compile('module m'//nl//'contains'//nl//'function begin_it() result(r)'//nl// &
 'integer::r(2),u,st'//nl//'u=7'//nl// &
 'open(u,file="source",action="read",status="old",iostat=st)'//nl//'r=st'//nl// &
 'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::r(2)'//nl// &
 'r=begin_it()'//nl//'if(any(r/=0))error stop 1'//nl//'end program')
 call reset();call execute_program(p,d,input_units=inputs)
 call check(d%code==0.and.inputs(1)%connected,'array-result ordinary opener executes')
 do k=1,3
  select case(k)
  case(1);control=''
  case(2);control=',status="unknown"'
  case(3);control=',status=state'
  end select
  call compile('module m'//nl//'contains'//nl//'function begin_it() result(r)'//nl// &
   'integer::r,u'//nl//'character(*),parameter::state="UNKNOWN"'//nl//'u=7'//nl// &
   'open(u,file="source",action="read"'//control//',iostat=r)'//nl// &
   'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::r'//nl// &
   'r=begin_it()'//nl//'if(r/=0)error stop 1'//nl//'end program')
  pc=0
  do j=1,p%nc
   if(p%code(j)%op==op_open_read)pc=j
  enddo
  call check(pc>0,'default or UNKNOWN read retains read opcode')
  call reset();call execute_program(p,d,input_units=inputs)
  call check(d%code==0.and.inputs(1)%connected,'default UNKNOWN read opens only authorized existing resource')
  call reset();inputs(1)%name='other'
  call execute_program(p,d,procedure_index=1,procedure_value=v,argument_values=noargs,input_units=inputs)
  call check(d%code==0.and.v%i==504.and..not.inputs(1)%connected,'UNKNOWN missing authority remains504')
  outputs(1)%name='source';d=diagnostic_t();call initialize_io_registry(registry,d,outputs=outputs)
  call check(d%code==0,'nonexistent name-only output capability setup')
  call execute_program(p,d,procedure_index=1,procedure_value=v,argument_values=noargs,io_registry=registry)
  call check(d%code==0.and.v%i==510,'UNKNOWN read cannot create nonexistent authorized output')
  call get_output_resource(registry,'source',data,exists,d)
  call check(d%code==0.and..not.exists,'UNKNOWN read never creates missing resource')
  q=p;q%code(pc)%items(1)=0
  call check(.not.valid_registry_inquire(q,q%code(pc)),'default read STATUS never permits missing ACTION')
  if(k==3)then
   q=p
   q%symbols(q%expressions(q%code(pc)%items(2))%symbol)%constant_value%s='OLD    '
   call check(.not.valid_registry_inquire(q,q%code(pc)),'UNKNOWN PARAMETER stale cache rejected')
   call reset();call execute_program(q,d,input_units=inputs)
   call check(d%code/=0,'UNKNOWN stale cache rejected at runtime')
   call check(.not.inputs(1)%connected,'stale UNKNOWN cache cannot connect resource')
  end if
 enddo
 print *,'PASS: function OPEN runtime checks:',checks
contains
 subroutine reset()
 inputs(1)=input_unit_t(unit=7,data='first'//nl//'second'//nl,name='source',connected=.false.)
 d=diagnostic_t();v=value_t()
 end subroutine
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'parse source')
 call verify_frontend(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'bind source')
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
