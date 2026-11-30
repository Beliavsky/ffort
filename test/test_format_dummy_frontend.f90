! SPDX-License-Identifier: MIT
program test_format_dummy_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a'),source='module m'//nl//'contains'//nl// &
 'function current_time(format,print_seconds) result(str)'//nl// &
 'character(*),intent(in)::format'//nl//'logical,intent(in),optional::print_seconds'//nl// &
 'character(8)::str'//nl//'str=format'//nl// &
 'if(present(print_seconds))then'//nl//'if(print_seconds)str="seconds"'//nl//'end if'//nl//'end function'//nl// &
 'subroutine copy(format,dest)'//nl//'character(*),intent(in)::format'//nl// &
 'character(*),intent(out)::dest'//nl//'dest=format'//nl//'end subroutine'//nl// &
 'integer function number(x,format)result(r)'//nl//'integer,intent(in)::x,format'//nl// &
 'r=x+format'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'character(8)::text'//nl//'integer::i'//nl// &
 'text=current_time("iso")'//nl//'if(text/="iso")error stop 1'//nl// &
 'text=current_time(format="24h",print_seconds=.true.)'//nl//'if(text/="seconds")error stop 2'//nl// &
 'call copy(format="am_pm",dest=text)'//nl//'if(text/="am_pm")error stop 3'//nl// &
 'i=number(format=4,x=3)'//nl//'if(i/=7)error stop 4'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,j,k,f,sub,n,fmt,flag,subfmt,numfmt,expr,callroot
 call parse_subset(source,p,d);call check(d%code==0,'parse contextual FORMAT dummies')
 call verify_frontend(source,p,d);call check(d%code==0,'bind full dummy lists independently')
 call execute_program(p,d);call check(d%code==0,'execute optional keyword and positional association')
 f=0;sub=0;n=0;expr=0;callroot=0
 do j=1,p%np
  if(p%procedures(j)%name=='current_time')f=j
  if(p%procedures(j)%name=='copy')sub=j
  if(p%procedures(j)%name=='number')n=j
 enddo
 call check(min(f,sub,n)>0,'locate three owners')
 fmt=p%procedures(f)%args(1);flag=p%procedures(f)%args(2)
 subfmt=p%procedures(sub)%args(1);numfmt=p%procedures(n)%args(2)
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_variable.and.p%expressions(j)%symbol==fmt)expr=j
  if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%symbol==f)callroot=j
 enddo
 call check(min(expr,callroot)>0,'locate source binding roles')
 do k=1,17
  bad=p
  select case(k)
  case(1);bad%procedures(f)%args=[flag]
  case(2);bad%procedures(f)%args=[flag,fmt]
  case(3);bad%procedures(sub)%args(1)=fmt
  case(4);bad%procedures(n)%args(2)=p%procedures(n)%args(1)
  case(5);bad%symbols(fmt)%name='fmt_arg'
  case(6);bad%symbols(fmt)%is_dummy=.false.
  case(7);bad%symbols(fmt)%scope=sub
  case(8);bad%symbols(flag)%is_optional=.false.
  case(9);bad%symbols(fmt)%is_optional=.true.
  case(10);bad%symbols(fmt)%is_target=.true.
  case(11);bad%symbols(numfmt)%typ=ty_real
  case(12);bad%expressions(expr)%symbol=subfmt
  case(13);bad%expressions(expr)%scope=sub
  case(14);bad%expressions(expr)%typ=ty_integer
  case(15);bad%expressions(callroot)%symbol=sub
  case(16);bad%procedures(f)%args=[fmt,fmt]
  case(17);bad%procedures(f)%args=[fmt,flag,fmt]
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call check(d%code/=0,'forged dummy association rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy binding retry')
 call execute_program(p,d);call check(d%code==0,'healthy execution retry')
 print *,'PASS: FORMAT dummy frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'check',checks,'mutation',k,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
