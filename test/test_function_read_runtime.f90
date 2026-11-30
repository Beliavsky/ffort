! SPDX-License-Identifier: MIT
program test_function_read_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_unit_t
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(value_t)::v,noargs(0)
 type(input_unit_t)::inputs(1)
 character(:),allocatable::source
 integer::checks=0,j,k,pc,f,root,s,parent,origpos
 source='module m'//nl//'contains'//nl// &
 'function take() result(r)'//nl//'integer::r,u,st'//nl//'u=7'//nl// &
 'read(u,*,iostat=st) r'//nl//'if(st/=0)r=-99'//nl//'end function'//nl// &
 'function outer() result(r)'//nl//'integer::r'//nl//'r=take()'//nl//'end function'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::x,a(3)'//nl// &
 'a=take()'//nl//'if(any(a/=11))error stop 1'//nl//'x=outer()'//nl// &
 'if(x/=22)error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0;f=0;root=0;parent=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 f=p%code(pc)%scope;s=p%expressions(p%code(pc)%items(1))%symbol
 do j=1,p%np
  if(trim(p%procedures(j)%name)=='outer')parent=j
 enddo
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%scope==0)root=j
 enddo
 call reset('11'//nl//'22'//nl//'33'//nl)
 call execute_program(p,d,input_units=inputs);call check(d%code==0,'ordinary reads and nested chain')
 call check(inputs(1)%position==7,'broadcast evaluates scalar reader once')
 do k=1,24
  q=base
  select case(k)
  case(1);q%code(pc)%a=0
  case(2);q%code(pc)%a=q%ne+1
  case(3);q%code(pc)%b=q%ne+1
  case(4);q%code(pc)%symbol=s
  case(5);q%code(pc)%c=1
  case(6);q%code(pc)%d=1
  case(7);q%code(pc)%third=1
  case(8);q%code(pc)%target=1
  case(9);q%code(pc)%component=1
  case(10);q%code(pc)%generic_id=1
  case(11);q%code(pc)%bound_type=1
  case(12);q%code(pc)%bound_binding=1
  case(13);q%code(pc)%advance_mode=1
  case(14);q%code(pc)%format='(i4)'
  case(15);q%code(pc)%items(1)=0
  case(16);q%code(pc)%items(1)=q%ne+1
  case(17);q%procedures(f)%is_pure=.true.
  case(18);q%procedures(f)%is_simple=.true.
  case(19);q%procedures(f)%is_elemental=.true.
  case(20);q%symbols(s)%is_parameter=.true.
  case(21);q%symbols(s)%is_pointer=.true.
  case(22);q%code(pc)%construct_name='bad'
  case(23);q%code(pc)%format_expr=q%ne+1
  case(24);q%code(pc)%scope=q%np+1
  end select
  call check(.not.valid_external_read(q,q%code(pc)),'invalid read proof')
  call reset('11'//nl//'22'//nl);call execute_program(q,d,input_units=inputs)
  call check(d%code/=0,'invalid read runtime')
  call check(inputs(1)%position==1,'invalid read leaves cursor')
 enddo
 do k=1,3
  q=base
  select case(k)
  case(1);q%procedures(parent)%is_pure=.true.
  case(2);q%procedures(parent)%is_simple=.true.
  case(3);q%procedures(parent)%is_elemental=.true.;q%procedures(parent)%has_impure_prefix=.true.
  end select
  call reset('11'//nl)
  call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,call_stack=[parent],input_units=inputs)
  call check(d%code/=0.and.index(d%message,'external READ is forbidden below PURE, SIMPLE or ELEMENTAL')>0, &
 'restricted active ancestor')
  call check(inputs(1)%position==1,'ancestor rejection before record')
 enddo
 call reset('11'//nl)
 call execute_program(base,d,constant_index=root,constant_value=v,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'module function call is not a constant expression')>0, &
 'constant expression rejects user-call root before reader')
 call check(inputs(1)%position==1,'constant evaluation leaves cursor')
 call reset('11'//nl)
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,io_in_progress=.true.,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'recursive I/O through an ordinary READ function')>0, &
 'output-active ordinary read rejected')
 call check(inputs(1)%position==1,'recursive read leaves cursor')
 call reset('11'//nl)
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==11,'fresh execution after failed effects')
 call reset('11'//nl)
 inputs(1)%unit=8
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0,'unbound input denied')
 call check(inputs(1)%position==1,'unbound input unchanged')
 call reset('bad'//nl//'33'//nl)
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==-99,'conversion error routed through IOSTAT')
 call check(inputs(1)%position==5,'conversion failure consumes existing list record')
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==33,'next invocation resumes after conversion record')
 call reset('')
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==-99.and.inputs(1)%endfile,'EOF status and shared endfile')
 call execute_program(base,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==-99,'past EOF status')
 ! Reverse ancestry: a newly admitted ordinary wrapper must not tunnel
 ! through a legacy explicit-IMPURE ELEMENTAL reader.
 q=base;q%procedures(f)%is_elemental=.true.;q%procedures(f)%has_impure_prefix=.true.
 call reset('11'//nl)
 call execute_program(q,d,procedure_index=f,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code==0.and.v%i==11,'legacy direct IMPURE ELEMENTAL read retained')
 call reset('11'//nl)
 call execute_program(q,d,procedure_index=parent,procedure_value=v,argument_values=noargs,input_units=inputs)
 call check(d%code/=0.and.index(d%message,'external READ is forbidden below PURE, SIMPLE or ELEMENTAL')>0, &
 'ordinary wrapper cannot reach IMPURE ELEMENTAL read')
 call check(inputs(1)%position==1,'reverse elemental chain rejection preserves cursor')
 q=base;q%code(pc)%op=op_backspace;deallocate(q%code(pc)%items)
 call check(.not.valid_backspace(q,q%code(pc)),'BACKSPACE synthetic READ keeps owner restriction')
 q=base;q%code(pc)%op=op_inquire_name;q%code(pc)%b=q%code(pc)%items(1)
 deallocate(q%code(pc)%items)
 call check(.not.valid_inquire_name(q,q%code(pc)),'INQUIRE NAME keeps owner restriction')
 print *,'PASS: function READ runtime checks:',checks
contains
 subroutine reset(text)
 character(*),intent(in)::text
 inputs(1)=input_unit_t(unit=7,data=text);d=diagnostic_t();v=value_t()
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
