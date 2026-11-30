! SPDX-License-Identifier: MIT
program test_open_file_expression
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:output_resource_t,io_registry_t,initialize_io_registry,get_output_resource,execute_program,validate_scalar_session_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,bad,healthy,seed,inspection
 type(diagnostic_t)::d
 type(output_resource_t)::outputs(1)
 type(io_registry_t)::registry
 character(:),allocatable::source,data,nested
 logical::exists
 integer::checks=0,j,k,pc,root,tr,var,tail,param
 outputs(1)%name='out'
 call initialize_io_registry(registry,d,outputs=outputs)
 call expect(d%code==0,'initialize bounded output authority')
 call compile(fixture('trim(name)//suffix'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'FILE TRIM/concat and omitted ACTION execute')
 healthy=p
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_write)pc=j
 enddo
 call expect(pc>0,'OPEN located')
 root=p%code(pc)%b;tr=p%expressions(root)%left;var=p%expressions(tr)%args(1)
 tail=p%expressions(root)%right;param=p%expressions(tail)%symbol
 call expect(p%code(pc)%items(1)==0,'omitted ACTION preserved, not manufactured')
 call seed_bytes()
 do k=1,43
  bad=p
  select case(k)
  case(1);bad%expressions(root)%left=root
  case(2);bad%expressions(root)%right=bad%ne+1
  case(3);bad%expressions(root)%kind=ex_user_call
  case(4);bad%expressions(root)%op='+'
  case(5);bad%expressions(root)%value=value_t(tag=ty_character,s='out')
  case(6);bad%expressions(root)%rank=1
  case(7);bad%expressions(root)%dims(1)=1_int64
  case(8);bad%expressions(root)%real_kind=8
  case(9);bad%expressions(root)%scope=0
  case(10);bad%expressions(root)%character_len=3
  case(11);bad%expressions(root)%third=1
  case(12);bad%expressions(root)%args=[tr,tail]
  case(13);bad%expressions(root)%parenthesized=.true.
  case(14);bad%expressions(root)%symbol=1
  case(15);bad%expressions(root)%lexical_block=1
  case(16);bad%expressions(tr)%op='adjustl'
  case(17);bad%expressions(tr)%args=[root]
  case(18);deallocate(bad%expressions(tr)%args)
  case(19)
   deallocate(bad%expressions(tr)%args);allocate(bad%expressions(tr)%args(-1:-1));bad%expressions(tr)%args=var
  case(20);bad%expressions(tr)%args=[var,var]
  case(21);bad%expressions(tr)%left=var
  case(22);bad%expressions(tr)%character_len=0
  case(23);bad%expressions(tr)%kind=ex_binary
  case(24);bad%expressions(var)%symbol=bad%ns+1
  case(25);bad%expressions(var)%symbol=param
  case(26);bad%expressions(var)%scope=0
  case(27);bad%expressions(var)%parenthesized=.true.
  case(28);bad%symbols(param)%constant_value%s='x'
  case(29);bad%symbols(param)%initializer_expr=var
  case(30);bad%symbols(param)%initializer_expr=root
  case(31);bad%symbols(param)%initializer_expr=tail
  case(32);allocate(bad%symbols(param)%constant_values(0))
  case(33);bad%symbols(param)%constant_value%i=1_int64
  case(34);bad%expressions(root)%generic_id=1
  case(35);bad%expressions(tr)%args=[0]
  case(36);bad%expressions(tail)%character_len=2
  case(37);bad%expressions(root)%intrinsic_mask=1
  case(38);bad%expressions(root)%length_expr=var
  case(39);bad%expressions(root)%value%real_kind=8
  case(40);bad%code(pc)%items(2)=0
  case(41);bad%code(pc)%items(3)=bad%code(pc)%items(2)
  case(42);bad%code(pc)%op=op_open_read
  case(43);bad%code(pc)%items(1)=tail
  end select
  call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'FILE/control schema mutation rejected by IR')
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call expect(d%code/=0,'FILE/control mutation rejected by adapter')
  d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
  call expect(d%code==2,'malformed FILE/control remains fatal despite ERR')
  call preserved()
 enddo
 ! Mutable scope tags cannot hide a structured transfer in the physical owner.
 do k=1,2
  bad=p;bad%code(pc+1)%scope=0
  if(k==2)bad%code(pc+1)%op=op_branch
  call expect(.not.valid_open_error_metadata(bad),'flat owner uses physical range, not forged scope')
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call expect(d%code/=0,'physical owner forgery rejected by adapter')
  d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
  call expect(d%code==2,'physical owner forgery rejected at runtime')
  call preserved()
 enddo
 ! Valid values with borrowed occurrence positions must not gain source authority.
 bad=p;bad%expressions(root)%line=bad%expressions(tr)%line;bad%expressions(root)%column=bad%expressions(tr)%column
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'concatenation occurrence substitution rejected')
 bad=p;bad%expressions(tr)%column=bad%expressions(var)%column
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'TRIM occurrence substitution rejected')
 call compile(fixture('trim("out ")'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'constant TRIM length executes')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_write)pc=j
 enddo
 root=p%code(pc)%b
 call expect(p%expressions(root)%character_len==3,'constant TRIM cached length is exact')
 bad=p;bad%expressions(root)%character_len=4
 call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'forged constant TRIM length rejected')
 d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
 call expect(d%code==2,'constant TRIM cache mutation fatal before ERR')
 call compile(fixture('trim("o ")//"ut"'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'constant trimmed concatenation executes')
 call compile(fixture('trim(trim(name))//suffix'))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'nested bounded TRIM executes')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_open_write)pc=j
 enddo
 root=p%code(pc)%b;tr=p%expressions(root)%left;var=p%expressions(tr)%args(1)
 bad=p;bad%expressions(tr)%column=bad%expressions(var)%column
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'outer TRIM cannot borrow identical inner call occurrence')
 bad=p;bad%expressions(var)%column=bad%expressions(tr)%column
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'inner TRIM cannot borrow identical outer call occurrence')
 call seed_bytes()
 call compile(fixture('trim(name)//suffix',undefined=.true.))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==2,'undefined FILE remains fatal before ERR target')
 call preserved()
 call compile(fixture('trim(name)//suffix',undefined=.true.,deferred=.true.))
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==2,'unallocated FILE remains fatal before ERR target')
 call preserved()
 d=diagnostic_t();call execute_program(healthy,d,io_registry=registry,max_steps=0_int64)
 call expect(d%code==2,'budget failure not converted into ERR branch')
 call preserved()
 nested='name'
 do j=1,35
  nested='trim('//nested//')'
 enddo
 d=diagnostic_t();call parse_subset(fixture(nested),bad,d)
 call expect(d%code/=0,'OPEN FILE subtree depth bounded')
 ! Plain completed transfer instructions do not create structured branch state.
 call compile('program p'//nl//'integer::n'//nl//'call roundtrip(n)'//nl// &
  'if(n/=7)error stop 80'//nl//'contains'//nl//'subroutine roundtrip(n)'//nl// &
  'integer,intent(out)::n'//nl//'integer::u,st'//nl//'character(16)::buffer'//nl//'u=20'//nl// &
  'open(u,file="out",status="replace",iostat=st,err=90)'//nl// &
  'write(u,"(i0)",iostat=st)7'//nl//'close(u)'//nl// &
  'open(u,file="out",action="read",status="old",iostat=st,err=90)'//nl// &
  'read(u,*,iostat=st)n'//nl//'close(u)'//nl// &
  'write(buffer,"(i0)")n'//nl//'read(buffer,*)n'//nl//'return'//nl// &
  '90 error stop 99'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d,io_registry=registry)
 call expect(d%code==0,'flat ERR owner supports direct external/internal transfer roundtrip')
 ! Computed FILE parameters retain the literal/alias/TRIM/concat subset.
 do k=1,2
  if(k==1)then
   nested='character(*),parameter::fname="o"//"ut"'//nl
  else
   nested='character(*),parameter::alias="out "'//nl// &
    'character(*),parameter::fname=trim(alias)'//nl
  endif
  call compile('program p'//nl//'call work()'//nl//'contains'//nl//'subroutine work()'//nl// &
   nested//'integer::u'//nl//'u=20'//nl// &
   'open(u,file=fname,status="replace",err=90)'//nl//'close(u)'//nl// &
   'return'//nl//'90 error stop 99'//nl//'end subroutine'//nl//'end program')
  call execute_program(p,d,io_registry=registry)
  call expect(d%code==0,'computed FILE parameter executes')
  do j=1,p%nc
   if(p%code(j)%op==op_open_write)pc=j
  enddo
  root=p%code(pc)%b;param=p%expressions(root)%symbol
  bad=p;bad%symbols(param)%constant_value%s='bad'
  call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'computed parameter cache rejected')
  d=diagnostic_t();call execute_program(bad,d,io_registry=registry)
  call expect(d%code==2,'computed parameter bad cache is fatal despite ERR')
  bad=p;bad%symbols(param)%initializer_expr=root
  call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'computed parameter cycle rejected')
  if(k==2)then
   tr=p%symbols(param)%initializer_expr;var=p%expressions(tr)%args(1)
   tail=p%expressions(var)%symbol
   bad=p;bad%symbols(tail)%is_parameter=.false.
   call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'computed parameter mutable dependency rejected')
   bad=p;bad%expressions(var)%scope=0
   call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'computed parameter foreign initializer scope rejected')
  endif
 enddo
 ! New metadata cannot be ignored by persistent-session canonical admission.
 d=diagnostic_t();call parse_subset('program p'//nl//'integer::x'//nl//'x=1'//nl//'end program',seed,d)
 call expect(d%code==0,'session metadata baseline parses')
 do k=1,3
  bad=seed
  select case(k)
  case(1);bad%code(1)%err_expr=1
  case(2);bad%code(1)%err_target=1
  case(3);bad%code(1)%statement_label=1
  end select
  d=diagnostic_t();call validate_scalar_session_program(bad,d)
  call expect(d%code/=0,'persistent session rejects stray OPEN label metadata')
 enddo
 d=diagnostic_t();call execute_program(healthy,d,io_registry=registry)
 call expect(d%code==0,'healthy retry after rejected OPEN inputs')
 print *, 'PASS: OPEN FILE expression native checks:',checks
contains
 function fixture(file,undefined,deferred)result(text)
  character(*),intent(in)::file
  logical,intent(in),optional::undefined,deferred
  character(:),allocatable::text,init,decl
  init='name="ou"'//nl;decl='character(4)::name'//nl
  if(present(undefined))then
   if(undefined)init=''
  endif
  if(present(deferred))then
   if(deferred)decl='character(:),allocatable::name'//nl
  endif
  text='program p'//nl//'call work()'//nl//'contains'//nl//'subroutine work()'//nl// &
   decl//'character(1),parameter::suffix="t"'//nl//'integer::u,st'//nl// &
   'u=20'//nl//'st=77'//nl//init//'open(u,file='//file//',status="replace",iostat=st,err=90)'//nl// &
   'close(u)'//nl//'return'//nl//'90 error stop 99'//nl//'end subroutine'//nl//'end program'
 end function
 subroutine compile(text)
  character(*),intent(in)::text
  source=text;d=diagnostic_t();call parse_subset(source,p,d)
  call expect(d%code==0,'FILE fixture parses')
  call verify_frontend(source,p,d)
  call expect(d%code==0,'FILE fixture source binds')
 end subroutine
 subroutine seed_bytes()
  d=diagnostic_t();call parse_subset('program p'//nl//'integer::u'//nl//'u=20'//nl// &
   'open(u,file="out",action="write",status="replace")'//nl//'write(u,"(i0)")7'//nl// &
   'close(u)'//nl//'end program',seed,d)
  call expect(d%code==0,'seed parses')
  call execute_program(seed,d,io_registry=registry)
  call expect(d%code==0,'seed committed bytes')
 end subroutine
 subroutine preserved()
  d=diagnostic_t();call get_output_resource(registry,'out',data,exists,d)
  call expect(d%code==0.and.exists.and.data=='7'//nl,'failed OPEN preserves bytes')
  call parse_subset('program p'//nl//'integer::u'//nl//'logical::tf'//nl//'u=20'//nl// &
   'inquire(unit=u,opened=tf)'//nl//'if(tf)error stop 88'//nl//'end program',inspection,d)
  call expect(d%code==0,'connection inspection parses')
  call execute_program(inspection,d,io_registry=registry)
  call expect(d%code==0,'failed OPEN creates no connection')
 end subroutine
 subroutine expect(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *, 'FAILED: ',label,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
