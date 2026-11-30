! SPDX-License-Identifier: MIT
program test_date_and_time_frontend
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl// &
  'character(12)::d,t,z,d2'//nl//'integer::v(8),v2(8)'//nl// &
  'call date_and_time(d,t,z,v)'//nl// &
  'call date_and_time(values=v2,zone=z,time=t,date=d2)'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 integer::checks=0,j,k,pc,pc2,e,e2,s2
 call compile(source)
 call execute_program(p,diag)
 call expect(diag%code==0,'all outputs execute')
 healthy=p;pc=0;pc2=0
 do j=1,p%nc
  if(p%code(j)%op/=op_date_and_time)cycle
  if(pc==0)then
   pc=j
  else
   pc2=j
  endif
 enddo
 call expect(pc>0.and.pc2>0,'distinct calls located')
 e=p%code(pc)%items(1);e2=p%code(pc2)%items(1);s2=p%expressions(e2)%symbol
 do k=1,19
  bad=p
  select case(k)
  case(1);bad%code(pc)%items(1)=0
  case(2);bad%code(pc)%items(1)=bad%code(pc)%items(2)
  case(3);bad%code(pc)%items(1)=e2
  case(4);bad%expressions(e)%symbol=s2
  case(5);bad%expressions(e)%line=p%expressions(e2)%line
  case(6);bad%expressions(e)%column=p%expressions(e2)%column
  case(7);bad%code(pc)%column=bad%code(pc)%column+1
  case(8);bad%code(pc)%line=bad%code(pc2)%line
  case(9);bad%code(pc)%d=1
  case(10);bad%code(pc)%statement_label=12
  case(11);bad%code(pc)%err_expr=e
  case(12);bad%code(pc)%items=[e]
  case(13);deallocate(bad%code(pc)%items)
  case(14);bad%expressions(e)%parenthesized=.true.
  case(15);bad%expressions(e)%scope=1
  case(16);bad%expressions(e)%character_len=7
  case(17);bad%expressions(e)%left=e
  case(18);bad%expressions(bad%code(pc)%items(4))%rank=2
  case(19);bad%symbols(bad%expressions(e)%symbol)%is_parameter=.true.
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'date metadata/source mutation rejected')
 enddo
 call compile('program p'//nl//'call date_and_time()'//nl//'end program')
 call execute_program(p,diag)
 call expect(diag%code==0,'no-argument call executes')
 call compile('program p'//nl//'integer(8)::v(10)'//nl//'v=-9'//nl// &
  'call date_and_time(values=v)'//nl//'end program')
 call execute_program(p,diag)
 call expect(diag%code==0,'integer8 values-only output executes without reading undefined tail')
 call compile('program p'//nl//'character(8)::d'//nl//'call date_and_time( &'//nl// &
  ' date=d)'//nl//'end program')
 call execute_program(p,diag)
 call expect(diag%code==0,'continued keyword output executes')
 call compile('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(d,t,z,v)'//nl// &
  'character(8),optional,intent(out)::d'//nl//'character(10),optional,intent(out)::t'//nl// &
  'character(5),optional,intent(out)::z'//nl//'integer,optional,intent(out)::v(:)'//nl// &
  'call date_and_time(d,t,z,v)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,diag)
 call expect(diag%code==0,'absent optional outputs forwarded without writes')
 call reject_source('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
  'call date_and_time()'//nl//'end subroutine'//nl//'end program','PURE call rejects')
 call reject_source('program p'//nl//'character(8)::d'//nl// &
  'call date_and_time(date=d,date=d)'//nl//'end program','duplicate keyword rejects')
 call reject_source('program p'//nl//'character(8)::d'//nl// &
  'call date_and_time((d))'//nl//'end program','parenthesized output rejects')
 call compile('program p'//nl//'character(7)::d'//nl//'character(0)::z'//nl// &
  'call date_and_time(date=d,zone=z)'//nl//'end program')
 call execute_program(p,diag)
 call expect(diag%code==0,'short and zero-length CHARACTER outputs execute')
 call compile('program p'//nl//'integer::x'//nl//'call date_and_time(x)'//nl// &
  'if(x/=17)error stop 1'//nl//'contains'//nl//'subroutine date_and_time(x)'//nl// &
  'integer,intent(out)::x'//nl//'x=17'//nl//'end subroutine'//nl//'end program')
 call expect(all(p%code(:p%nc)%op/=op_date_and_time),'user procedure shadow keeps CALL opcode')
 call execute_program(p,diag)
 call expect(diag%code==0,'user procedure shadow executes')
 diag=diagnostic_t();call execute_program(healthy,diag)
 call expect(diag%code==0,'healthy retry after rejected metadata')
 print *, 'PASS: DATE_AND_TIME frontend checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,p,diag)
 call expect(diag%code==0,'parse fixture')
 call verify_frontend(text,p,diag)
 call expect(diag%code==0,'bind fixture')
 end subroutine
 subroutine reject_source(text,label)
 character(*),intent(in)::text,label
 diag=diagnostic_t();call parse_subset(text,bad,diag)
 call expect(diag%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED: ',label,' mutation=',k
 if(allocated(diag%message))print *,diag%message
 error stop 1
 end subroutine
end program
