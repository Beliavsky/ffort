! SPDX-License-Identifier: MIT
program test_read_end_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,input_resource_t,io_registry_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(input_resource_t)::resources(1)
 type(io_registry_t)::registry
 type(instruction_t)::measure
 character(:),allocatable::source
 integer::checks=0,j,k,pc,target,loop_pc,readroot,owner,lastpc,other
 source='module m'//nl//'contains'//nl//'integer function count_records(filename)result(n)'//nl// &
 'character(*),intent(in)::filename'//nl//'integer::u'//nl// &
 'open(newunit=u,file=filename,action="read",status="old")'//nl//'n=0'//nl//'do'//nl// &
 'read(unit=u,fmt=*,end=100)'//nl//'n=n+1'//nl//'end do'//nl// &
 '100 continue'//nl//'close(u)'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::n'//nl//'n=count_records("source")'//nl// &
 'if(n/=3)error stop 1'//nl//'n=count_records("source")'//nl//'if(n/=3)error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0;loop_pc=0
 do j=1,p%nc
  if(p%code(j)%end_expr/=0)pc=j
  if(p%code(j)%op==op_do)loop_pc=j
 enddo
 call check(pc>0.and.loop_pc>0,'READ END and bare DO located')
 target=p%code(pc)%end_target;readroot=p%code(pc)%end_expr;owner=p%code(pc)%scope
 lastpc=p%procedures(owner)%last
 call reset('first'//nl//nl//'last');call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'exact count pattern empty READ first EOF CLOSE and repeated call')
 call reset('first'//achar(13)//nl//achar(13)//nl//'last'//achar(13)//nl)
 call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'blank CRLF records count once and trailing delimiter creates no extra record')
 do k=1,35
  q=base
  select case(k)
  case(1);q%code(pc)%end_expr=0
  case(2);q%code(pc)%end_target=0
  case(3);q%code(pc)%end_expr=q%ne+1
  case(4);q%code(pc)%end_target=q%nc+1
  case(5);q%code(pc)%end_target=pc
  case(6);q%code(pc)%end_target=loop_pc
  case(7);q%code(pc)%end_target=target+1
  case(8);q%code(target)%statement_label=101
  case(9);q%code(target)%statement_label=0
  case(10);q%code(target)%op=op_return
  case(11);q%code(target)%scope=0
  case(12);q%code(pc)%scope=0
  case(13);q%expressions(readroot)%value%i=0
  case(14);q%expressions(readroot)%value%i=100000
  case(15);q%expressions(readroot)%real_kind=8
  case(16);q%expressions(readroot)%scope=0
  case(17);q%expressions(readroot)%left=readroot
  case(18);q%code(pc)%format='(a)'
  case(19);q%code(pc)%a=0
  case(20);q%code(pc)%op=op_read_internal
  case(21);q%code(pc)%lexical_block=1
  case(22);q%code(target)%lexical_block=1
  case(23);q%code(loop_pc)%d=0
  case(24);q%code(loop_pc)%target=target+1
  case(25);q%code(target-1)%a=loop_pc+1
  case(26);q%code(pc+1)%op=op_jump;q%code(pc+1)%scope=0
  case(27);q%code(pc+1)%end_expr=readroot;q%code(pc+1)%end_target=target
  case(28);q%code(target)%end_expr=readroot;q%code(target)%end_target=target
  case(29);q%code(pc)%err_expr=readroot;q%code(pc)%err_target=target
  case(30);q%code(pc+1)%statement_label=100
  case(31);q%procedures(owner)%first=pc
  case(32);q%procedures(owner)%last=target-1
  case(33);q%code(loop_pc)%construct_name='named'
  case(34);q%code(target-1)%d=2
  case(35);q%code(pc)%statement_label=100
  endselect
  call check(.not.valid_read_end_metadata(q),'malformed END global proof')
  call check(.not.valid_open_error_metadata(q),'combined global guard rejects malformed END')
  d=diagnostic_t();call verify_frontend(source,q,d)
  call check(d%code/=0,'malformed END source binding')
  call reset('first'//nl//nl//'last');call execute_program(q,d,io_registry=registry)
  call check(d%code/=0,'malformed END denied before execution')
 enddo
 ! A non-READ opcode outside the END owner cannot smuggle new fields either.
 q=base;other=q%entry_pc;q%code(other)%end_expr=readroot;q%code(other)%end_target=target
 call check(.not.valid_read_end_metadata(q),'foreign opcode END fields globally rejected')
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'unrelated opcode metadata rejected without input authority')
 call compile('program p'//nl//'integer::u,n,st,b'//nl// &
 'open(newunit=u,file="source",action="read")'//nl//'call one(u,n,st,b)'//nl// &
 'if(st>=0.or.b/=0)error stop 1'//nl//'call one(u,n,st,b)'//nl// &
 'if(st<=0.or.b/=1)error stop 2'//nl//'close(u)'//nl//'contains'//nl// &
 'subroutine one(u,n,st,b)'//nl//'integer,intent(in)::u'//nl// &
 'integer,intent(out)::n,st,b'//nl//'b=0'//nl// &
 'read(u,*,iostat=st,end=100)n'//nl//'b=1'//nl//'100 continue'//nl//'end subroutine'//nl//'end program')
 call reset('');call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'first EOF branches after IOSTAT and pastEOF does not branch')
 call compile(probe_source('if(st<=0.or.b/=1)error stop 1'))
 call reset('bad'//nl);call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'conversion error positive and does not take END')
 call compile(probe_source('if(st/=0.or.b/=1.or.n/=7.or.m/=8)error stop 1'))
 call reset('/'//nl);call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'slash preserves values and does not take END')
 call compile(probe_source('if(st/=0.or.b/=1.or.n/=7.or.m/=9)error stop 1'))
 call reset(',9'//nl);call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'null preserves first target and remaining conversion proceeds')
 call compile(probe_source('print *,n'))
 call reset('1 bad'//nl);call execute_program(p,d,io_registry=registry)
 call check(d%code/=0.and.index(d%message,'uninitialized')>0,'conversion failure invalidates partial prefix targets')
 call compile('module m'//nl//'contains'//nl//'function nested()result(n)'//nl//'integer::n,u,st'//nl// &
 'open(newunit=u,file="source",action="read")'//nl//'n=0'//nl//'do'//nl//'do'//nl// &
 'read(u,*,end=100,iostat=st)'//nl//'n=n+1'//nl//'enddo'//nl//'enddo'//nl// &
 '100 continue'//nl//'close(u)'//nl//'end function'//nl//'end module'//nl//'program p'//nl// &
 'use m'//nl//'integer::n'//nl//'n=nested()'//nl//'if(n/=2)error stop 1'//nl// &
 'n=nested()'//nl//'if(n/=2)error stop 2'//nl//'end program')
 call reset('bad arbitrary text'//nl//'last');call execute_program(p,d,io_registry=registry)
 call check(d%code==0,'END exits all nested bare loops and empty READ never converts record text')
 print *,'instruction_t storage bits:',storage_size(measure)
 print *,'PASS: READ END runtime checks:',checks
contains
 function probe_source(assertion)result(text)
  character(*),intent(in)::assertion
  character(:),allocatable::text
  text='program p'//nl//'integer::u,n,m,st,b'//nl//'n=7;m=8'//nl// &
  'open(newunit=u,file="source",action="read")'//nl//'call one(u,n,m,st,b)'//nl// &
  assertion//nl//'close(u)'//nl//'contains'//nl//'subroutine one(u,n,m,st,b)'//nl// &
  'integer,intent(in)::u'//nl//'integer,intent(inout)::n,m'//nl//'integer,intent(out)::st,b'//nl// &
  'b=0'//nl//'read(u,*,end=100,iostat=st)n,m'//nl//'b=1'//nl//'100 continue'//nl// &
  'end subroutine'//nl//'end program'
 end function
 subroutine reset(data)
  character(*),intent(in)::data
  resources(1)=input_resource_t(name='source',data=data);d=diagnostic_t()
  call initialize_io_registry(registry,d,resources=resources)
  call check(d%code==0,'explicit resource initialization')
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
