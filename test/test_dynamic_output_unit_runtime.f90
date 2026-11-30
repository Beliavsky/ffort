! SPDX-License-Identifier: MIT
program test_dynamic_output_unit_runtime
 use,intrinsic::iso_fortran_env,only:int64,output_unit,error_unit
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,output_resource_t,io_registry_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,data
 character(128)::line
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 integer::checks=0,k,j,pc,e,f,result,dummy,ios,arg,sym
 logical::exists
 source='program p'//nl//'write(pick(6),"(a)")"OK"'//nl//'contains'//nl// &
 'integer function pick(n) result(u)'//nl//'integer,intent(in)::n'//nl//'u=n'//nl//'end function'//nl//'end program'
 call compile(source);base=p
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_print)pc=j
 enddo
 e=p%code(pc)%a;f=p%expressions(e)%symbol;result=p%procedures(f)%result_symbol
 dummy=p%procedures(f)%args(1);arg=p%expressions(e)%args(1)
 call check(valid_write_output_unit(p,e,0,0),'computed call public guard')
 call check(.not.valid_runtime_output_unit(p,e,0,0),'READ guard not broadened')
 call reset_output();call execute_program(p,d);call check(d%code==0,'function stdout unit executes')
 rewind(output_unit);read(output_unit,'(a)',iostat=ios)line
 call check(ios==0.and.trim(line)=='OK','correct stdout record')
 do k=1,35
  q=base
  select case(k)
  case(1);q%code(pc)%symbol=dummy
  case(2);q%expressions(e)%scope=999
  case(3);q%expressions(e)%typ=ty_real
  case(4);q%expressions(e)%real_kind=2
  case(5);q%expressions(e)%rank=1
  case(6);q%expressions(e)%extent=1
  case(7);q%expressions(e)%dims(1)=1
  case(8);q%expressions(e)%character_len=0
  case(9);q%expressions(e)%length_expr=arg
  case(10);q%expressions(e)%left=arg
  case(11);q%expressions(e)%right=arg
  case(12);q%expressions(e)%stride=arg
  case(13);q%expressions(e)%left2=arg
  case(14);q%expressions(e)%right3=arg
  case(15);q%expressions(e)%third=arg
  case(16);q%expressions(e)%generic_id=q%ng+1
  case(17);q%expressions(e)%bound_type=1
  case(18);q%expressions(e)%bound_binding=1
  case(19);q%expressions(e)%constructor_owner=1
  case(20);q%expressions(e)%intrinsic_mask=1
  case(21);q%expressions(e)%value%i=6
  case(22);q%expressions(e)%op='pick'
  case(23);q%expressions(e)%triplet(2)=.true.
  case(24);q%expressions(e)%args(1)=e
  case(25);q%expressions(e)%args(1)=0
  case(26);q%expressions(e)%symbol=q%np+1
  case(27);q%procedures(f)%is_subroutine=.true.
  case(28);q%procedures(f)%has_impure_prefix=.true.
  case(29);q%procedures(f)%result_symbol=q%ns+1
  case(30);q%symbols(result)%rank=1
  case(31);q%symbols(dummy)%is_pointer=.true.
  case(32);q%symbols(dummy)%scope=999
  case(33);q%expressions(arg)%value%tag=ty_real
  case(34);q%expressions(arg)%left=arg
  case(35);q%expressions(arg)%scope=999
  end select
  call check(.not.valid_write_output_unit(q,e,q%code(pc)%symbol,0),'invalid unit tree rejected')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed unit')
  call reset_output();d=diagnostic_t();call execute_program(q,d)
  call check(d%code/=0,'runtime rejects malformed unit');call empty_output()
 enddo
 k=0
 q=base
 deallocate(q%expressions);allocate(q%expressions(2:size(base%expressions)+1))
 q%expressions=base%expressions
 call check(.not.valid_write_output_unit(q,1,0,0),'noncanonical expression lower bound rejected safely')
 q=base;q%expressions(e)%lexical_block=1;q%expressions(arg)%lexical_block=1
 d=diagnostic_t();call reset_output();call execute_program(q,d)
 call check(d%code/=0,'computed unit cannot select unrelated lexical block');call empty_output()
 call compile('program p'//nl//'integer,parameter::u=3+3'//nl//'write(u+0,"(a)")"CACHE"'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'computed parameter unit cache proof')
 sym=0
 do j=1,p%ns
  if(p%symbols(j)%name=='u')sym=j
 enddo
 call check(sym>0,'parameter identity')
 q=p;q%symbols(sym)%constant_value%i=7
 call reset_output();d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'forged computed parameter cache denied');call empty_output()
 source='module stat_out'//nl//'use iso_fortran_env,only:output_unit'//nl// &
 'implicit none'//nl//'private'//nl//'public::show_stat'//nl// &
 'integer,parameter::stdout_alias=output_unit'//nl// &
 'interface default'//nl//'module procedure fallback'//nl//'end interface'//nl//'contains'//nl// &
 'subroutine show_stat(title,outu)'//nl//'character(*),intent(in),optional::title'//nl// &
 'integer,intent(in),optional::outu'//nl// &
 'if(present(title))write(default(stdout_alias,outu),"(a)")trim(title)'//nl// &
 'write(default(output_unit,outu),"(a)")"DIRECT"'//nl//'end subroutine'//nl// &
 'elemental integer function fallback(def,opt) result(u)'//nl//'integer,intent(in)::def'//nl// &
 'integer,intent(in),optional::opt'//nl//'u=def'//nl//'if(present(opt))u=opt'//nl//'end function'//nl// &
 'end module'//nl//'program p'//nl//'use stat_out,only:show_stat'//nl// &
 'call show_stat("ALIAS")'//nl//'end program'
 call compile(source)
 call reset_output();call execute_program(p,d)
 call check(d%code==0,'direct and aliased OUTPUT_UNIT in generic WRITE with optional forwarding')
 rewind(output_unit);read(output_unit,'(a)',iostat=ios)line
 call check(ios==0.and.trim(line)=='ALIAS','module stdout PARAMETER alias')
 read(output_unit,'(a)',iostat=ios)line
 call check(ios==0.and.trim(line)=='DIRECT','direct intrinsic output unit in call tree')
 sym=0
 do j=1,p%ns
  if(p%symbols(j)%name=='stdout_alias')sym=j
 enddo
 call check(sym>0,'stdout alias binding')
 q=p;q%symbols(sym)%constant_value%i=20_int64
 call reset_output();d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'forged OUTPUT_UNIT alias cache denied');call empty_output()
 do j=1,p%ns
  if(p%symbols(j)%intrinsic_import=='output_unit')sym=j
 enddo
 call check(p%symbols(sym)%intrinsic_import=='output_unit','OUTPUT_UNIT import binding')
 q=p;q%symbols(sym)%constant_value%i=20_int64
 call reset_output();d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'forged intrinsic OUTPUT_UNIT cache denied');call empty_output()
 call compile('program p'//nl//'write(pick(6),"(a)")"OPTIONAL"'//nl//'contains'//nl// &
 'integer function pick(n,opt) result(u)'//nl//'integer,intent(in)::n'//nl// &
 'integer,intent(in),optional::opt'//nl//'u=n'//nl//'if(present(opt))u=opt'//nl//'end function'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'omitted optional argument cache walk safe')
 call compile('program p'//nl//'real::a,b,c'//nl//'call random_seed()'//nl//'call random_number(a)'//nl// &
 'call random_number(b)'//nl//'call random_seed()'//nl//'write(pick(),"(a)")""'//nl// &
 'call random_number(c)'//nl//'if(c/=b)error stop 1'//nl//'contains'//nl// &
 'integer function pick() result(u)'//nl//'real::r'//nl//'call random_number(r)'//nl//'u=6'//nl// &
 'end function'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'unit callback consumes RNG exactly once')
 call compile('program p'//nl//'write(pick(),"(a)")"OUTER"'//nl//'contains'//nl// &
 'integer function pick() result(u)'//nl//'print *,"INNER"'//nl//'u=6'//nl//'end function'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code/=0,'reentrant unit output denied');call empty_output()
 call compile('program p'//nl//'write(3+3,"(a)")"ARITH"'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'arithmetic stdout unit')
 call compile('program p'//nl//'integer::u=6'//nl//'write((u),"(a)")"PAREN"'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'parenthesized whole scalar unit')
 call compile('program p'//nl//'write(max(6,2),"(a)")"INTRINSIC"'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'intrinsic scalar unit')
 outputs(1)%name='out';d=diagnostic_t();call initialize_io_registry(registry,d,outputs=outputs)
 call check(d%code==0,'explicit virtual registry')
 call compile('program p'//nl//'integer::st'//nl// &
 'open(20,file="out",action="write",status="replace")'//nl// &
 'write(pick(20),"(a)",iostat=st)"VIRTUAL"'//nl//'if(st/=0)error stop 1'//nl//'close(20)'//nl// &
 'contains'//nl//'integer function pick(n) result(u)'//nl//'integer,intent(in)::n'//nl// &
 'u=n'//nl//'end function'//nl//'end program')
 call reset_output();call execute_program(p,d,io_registry=registry);call check(d%code==0,'computed virtual IOSTAT transfer')
 call get_output_resource(registry,'out',data,exists,d);call check(d%code==0.and.exists.and.data=='VIRTUAL'//nl,'virtual bytes committed')
 call empty_output()
 call compile('program p'//nl//'write(19+1,"(a)")"DENIED"'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code/=0,'unbound virtual unit denied');call empty_output()
 call compile('program p'//nl//'integer::st'//nl//'write(3+3,"(a)",iostat=st)"DENIED"'//nl// &
 'if(st/=501)error stop 1'//nl//'end program')
 call reset_output();call execute_program(p,d);call check(d%code==0,'stdout IOSTAT retained virtual status boundary');call empty_output()
 call reset_output();d=diagnostic_t();call execute_program(base,d,max_steps=1_int64)
 call check(d%code/=0,'low budget fails before record');call empty_output()
 write(error_unit,'(a,i0)')'PASS: dynamic output-unit runtime checks: ',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'fixture parses')
  call verify_frontend(text,p,d);call check(d%code==0,'fixture source binds')
 end subroutine
 subroutine reset_output()
  close(output_unit);open(unit=output_unit,status='scratch',action='readwrite',form='formatted')
 end subroutine
 subroutine empty_output()
  rewind(output_unit);read(output_unit,'(a)',iostat=ios)line
  call check(ios<0,'no stdout leaked')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  write(error_unit,*)'FAIL ',trim(label),' mutation=',k
  if(allocated(d%message))write(error_unit,*)d%message
  error stop 1
 end subroutine
end program
