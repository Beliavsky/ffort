! SPDX-License-Identifier: MIT
program test_standard_input_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,standard_input_t
 implicit none
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(standard_input_t)::input
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 integer::checks=0,pc,j,k,s,calls=0,mode=0
 source='program p'//nl//'character(4)::text'//nl//'integer::st'//nl// &
 "read(*,'(a) ',iostat=st)text"//nl//"if(st/=0.or.text/='abcd')error stop 1"//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'READ located');s=p%expressions(p%code(pc)%items(1))%symbol
 call reset('abcdef'//nl//'next'//nl)
 call execute_program(p,d,standard_input=input)
 call check(d%code==0,'explicit bytes truncate target and consume whole record')
 call check(input%position==8,'record cursor')
 d=diagnostic_t();call execute_program(p,d)
 call check(d%code/=0.and.d%message=='standard input is not explicitly supplied','no implicit standard input')
 do k=1,25
  q=base
  select case(k)
  case(1);q%code(pc)%format='(i4)'
  case(2);deallocate(q%code(pc)%format)
  case(3);q%code(pc)%a=-1
  case(4);q%code(pc)%items(1)=0
  case(5);q%code(pc)%items=[q%code(pc)%items(1),q%code(pc)%items(1)]
  case(6);q%code(pc)%format_expr=q%code(pc)%items(1)
  case(7);q%code(pc)%symbol=s
  case(8);q%code(pc)%c=1
  case(9);q%code(pc)%d=1
  case(10);q%code(pc)%third=1
  case(11);q%code(pc)%target=1
  case(12);q%code(pc)%component=1
  case(13);q%code(pc)%generic_id=1
  case(14);q%code(pc)%advance_mode=1
  case(15);q%code(pc)%b=q%ne+1
  case(16);q%code(pc)%construct_name='bad'
  case(17);q%code(pc)%scope=q%np+1
  case(18);q%symbols(s)%is_pointer=.true.
  case(19);q%symbols(s)%is_parameter=.true.
  case(20);q%symbols(s)%dummy_intent=1
  case(21);q%symbols(s)%is_allocatable=.true.
  case(22);q%expressions(q%code(pc)%items(1))%lexical_block=1
  case(23);q%expressions(q%code(pc)%items(1))%left=1
  case(24);q%expressions(q%code(pc)%items(1))%character_len=5
  case(25);q%symbols(s)%character_len=5;q%expressions(q%code(pc)%items(1))%character_len=5
  endselect
  call check(.not.valid_external_read(q,q%code(pc)),'invalid metadata proof')
  call reset('abcdef'//nl);call execute_program(q,d,standard_input=input)
  call check(d%code/=0.and.input%position==1,'invalid metadata before cursor')
  input=standard_input_t();input%reader=>reader;calls=0;mode=0;d=diagnostic_t()
  call execute_program(q,d,standard_input=input)
  call check(d%code/=0.and.calls==0,'invalid metadata before callback')
 enddo
 p=base
 input=standard_input_t();input%reader=>reader;calls=0;mode=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.calls==1,'explicit callback')
 call check(input%bytes_read==6,'callback byte count')
 d=diagnostic_t();calls=0
 call execute_program(p,d,standard_input=input,max_steps=100_int64)
 call check(d%code/=0.and.calls==0,'preflight budget before callback')
 do mode=1,4
  input=standard_input_t();input%reader=>reader;calls=0;d=diagnostic_t()
  call execute_program(p,d,standard_input=input)
  call check(d%code/=0.and.calls==1,'callback malformed or error caught')
  call check(input%bytes_read==65537,'failed callback conservatively charged')
 enddo
 input=standard_input_t();input%reader=>reader;input%data='abc';calls=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input)
 call check(d%code/=0.and.calls==0,'conflicting capabilities rejected')
 input=standard_input_t();calls=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input);call check(d%code/=0,'empty authority rejected')
 p=base
 do k=1,6
  call reset('abcdef'//nl)
  select case(k)
  case(1);input%position=0
  case(2);input%position=len(input%data)+2
  case(3);input%bytes_read=-1
  case(4);input%bytes_read=4194305
  case(5);input%data=repeat('x',4194305)
  case(6);input%data='ab'//achar(0)//'cd'//nl
  endselect
  call execute_program(p,d,standard_input=input)
  call check(d%code/=0,'malformed capability or text rejected')
 enddo
 call reset('abcdef'//achar(13)//nl)
 call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.input%position==9,'CRLF record')
 call reset('abcdef');call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.input%position==7,'unterminated final record')
 call reset(repeat('a',65537)//nl)
 call execute_program(p,d,standard_input=input)
 call check(d%code/=0.and.input%position==1,'overlong supplied record precommit')
 input=standard_input_t();input%reader=>reader;input%bytes_read=4194304-65536
 calls=0;mode=0;d=diagnostic_t();call execute_program(p,d,standard_input=input)
 call check(d%code/=0.and.calls==0,'aggregate callback reservation before effect')
 call compile('program p'//nl//'character(4)::x'//nl//'integer::st'//nl// &
 "read(*,'(a)',iostat=st)x"//nl//'if(st/=-1)error stop 1'//nl// &
 "read(*,'(a)',iostat=st)x"//nl//'if(st<=0)error stop 2'//nl//'end program')
 call reset('');call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.input%endfile,'EOF and past EOF')
 call compile('program p'//nl//'character(4)::x'//nl//'integer::i,st'//nl// &
 'do i=1,20'//nl//"read(*,'(a)',iostat=st)x"//nl//"if(st/=0.or.x/='abcd')error stop 1"//nl// &
 'end do'//nl//'end program')
 input=standard_input_t();input%reader=>reader;calls=0;mode=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.calls==20,'callback reservation refunded for short records')
 call compile('module m'//nl//'contains'//nl//'impure elemental function f(n) result(r)'//nl// &
 'integer,intent(in)::n'//nl//'integer::r,st'//nl//'character(4)::x'//nl//"read(*,'(a)',iostat=st)x"//nl// &
 'r=1'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
 'print *,f(1)'//nl//'end program')
 input=standard_input_t();input%reader=>reader;calls=0;mode=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input)
 call check(d%code/=0.and.calls==0.and. &
 d%message=='standard input is forbidden during constant or recursive I/O evaluation', &
 'legacy IMPURE callback forbidden inside PRINT')
 call compile('module m'//nl//'contains'//nl//'function f() result(r)'//nl// &
 'integer::r,st'//nl//'character(4)::x'//nl//"read(*,'(a)',iostat=st)x"//nl// &
 "if(st/=0.or.x/='abcd')error stop 1"//nl//'r=1'//nl//'end function'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::a(3)'//nl// &
 'a=f()'//nl//'if(any(a/=1))error stop 2'//nl//'end program')
 input=standard_input_t();input%reader=>reader;calls=0;mode=0;d=diagnostic_t()
 call execute_program(p,d,standard_input=input)
 call check(d%code==0.and.calls==1,'nested ordinary callback shared and sampled once')
 call compile('program p'//nl//'character(0)::z'//nl//'character(4)::x'//nl//'integer::st'//nl// &
 "read(*,'(a)',iostat=st)z"//nl//'if(st/=0)error stop 1'//nl// &
 "read(*,'(a)',iostat=st)x"//nl//"if(st/=0.or.x/='q   ')error stop 2"//nl//'end program')
 call reset('discard'//nl//'q'//nl);call execute_program(p,d,standard_input=input)
 call check(d%code==0,'zero-length destination consumes record and short record pads')
 print *,'PASS: standard input runtime checks:',checks
contains
 subroutine reader(record,length,status)
  character(65536),intent(out)::record
  integer,intent(out)::length,status
  calls=calls+1;record='abcdef';length=6;status=0
  select case(mode)
  case(1);length=65537
  case(2);length=0;status=-2
  case(3);record(1:1)=achar(0)
  case(4);length=0;status=501
  endselect
 end subroutine
 subroutine reset(data)
  character(*),intent(in)::data
  input=standard_input_t();input%data=data;d=diagnostic_t()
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
