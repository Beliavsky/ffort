! SPDX-License-Identifier: MIT
program test_host_array_write_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 character(:),allocatable::source
 integer::checks=0,j,k,pc,s,f,h
 source='module m'//nl//'contains'//nl//'integer function run()'//nl// &
 'integer::a(2)'//nl//'a=[10,20]'//nl//'call host(a,2)'//nl//'run=sum(a)'//nl// &
 'end function'//nl//'recursive subroutine host(a,n)'//nl// &
 'integer,intent(inout)::a(:)'//nl//'integer,intent(in)::n'//nl//'integer::b(2)'//nl// &
 'b=[100,200]'//nl//'if(n>0)then'//nl//'call host(b,n-1)'//nl// &
 'if(any(b/=[102,200]))error stop 10'//nl//'end if'//nl// &
 'call child(2)'//nl//'contains'//nl//'recursive subroutine child(k)'//nl// &
 'integer,intent(in)::k'//nl//'a(1)=a(1)+1'//nl//'if(k>1)call child(k-1)'//nl// &
 'end subroutine'//nl//'end subroutine'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x'//nl//'x=run()'//nl// &
 'if(x/=32)error stop 1'//nl//'x=run()'//nl//'if(x/=32)error stop 2'//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
 if(p%code(j)%op/=op_assign)cycle
 s=p%code(j)%symbol
 if(s<1.or.s>p%ns)cycle
 if(p%symbols(s)%name=='a'.and.p%code(j)%scope/=p%symbols(s)%scope)pc=j
 enddo
 call check(pc>0,'find captured element assignment')
 s=p%code(pc)%symbol;f=p%code(pc)%scope;h=p%procedures(f)%parent_procedure
 call check(valid_host_array_assignment(p,p%code(pc),f),'eligible host assignment')
 call execute_program(p,d);call check(d%code==0,'recursive hosts and recursive children keep activation identity')
 d=diagnostic_t();call execute_program(p,d);call check(d%code==0,'independent execution reset')
 do k=1,20
 q=base
 select case(k)
 case(1);q%code(pc)%c=1
 case(2);q%code(pc)%d=1
 case(3);q%code(pc)%b=0
 case(4);q%code(pc)%a=q%ne+1
 case(5);q%code(pc)%lexical_block=1
 case(6);q%code(pc)%end_target=1
 case(7);q%symbols(s)%is_pointer=.true.
 case(8);q%symbols(s)%is_allocatable=.true.
 case(9);q%symbols(s)%is_saved=.true.
 case(10);q%symbols(s)%is_optional=.true.
 case(11);q%symbols(s)%is_target=.true.
 case(12);q%symbols(s)%rank=2
 case(13);q%symbols(s)%dummy_intent=1
 case(14);q%symbols(s)%is_dummy=.false.
 case(15);q%symbols(s)%scope=f
 case(16);q%procedures(f)%parent_procedure=0
 case(17);q%procedures(f)%is_pure=.true.
 case(18);q%procedures(f)%is_simple=.true.
 case(19);q%procedures(f)%is_elemental=.true.
 case(20);q%expressions(q%code(pc)%a)%left=q%code(pc)%a
 end select
 call check(.not.valid_host_array_assignment(q,q%code(pc),f),'malformed host assignment permission denied')
 d=diagnostic_t();call verify_frontend(source,q,d)
 call check(d%code/=0,'mutated source binding denied')
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'mutated permission cannot execute under ordinary root')
 enddo
 do k=1,3
 source='module m'//nl//'contains'//nl//'integer function run()'//nl// &
 'integer::a(-2:-1)'//nl//'call host(a)'//nl
 if(k==2)then
 source=source//'run=a(-1)'//nl
 else
 source=source//'run=a(-2)'//nl
 endif
 source=source//'end function'//nl//'subroutine host(a)'//nl// &
 'integer,intent(out)::a(:)'//nl//'call child()'//nl//'contains'//nl//'subroutine child()'//nl
 if(k==3)then
 source=source//'a(3)=17'//nl
 else
 source=source//'a(1)=17'//nl
 endif
 source=source//'end subroutine'//nl//'end subroutine'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::x'//nl//'x=run()'//nl// &
 'if(x/=17)error stop 1'//nl//'end program'
 call compile(source);call execute_program(p,d)
 if(k==1)then
 call check(d%code==0,'nonunit lower bound rebased and selected OUT element defined')
 else if(k==2)then
 call check(d%code/=0.and.index(d%message,'uninitialized')>0,'untouched OUT element remains undefined')
 else
 call check(d%code/=0.and.index(d%message,'bounds')>0,'out of bounds captured assignment rejected')
 endif
 enddo
 source='module m'//nl//'contains'//nl//'subroutine host(a)'//nl// &
 'integer,intent(inout)::a(:)'//nl//'integer::x'//nl//'x=peek()'//nl//'contains'//nl// &
 'integer function peek()'//nl//'call harmless()'//nl//'peek=0'//nl//'end function'//nl// &
 'subroutine harmless()'//nl//'continue'//nl//'end subroutine'//nl// &
 'subroutine writer()'//nl//'a(1)=77'//nl//'end subroutine'//nl//'end subroutine'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'integer::a(2)'//nl// &
 'a=[1,2]'//nl//'call host(a)'//nl//'if(any(a/=[1,2]))error stop 1'//nl//'end program'
 call compile(source);call execute_program(p,d)
 call check(d%code==0,'ordinary sibling with harmless call remains valid')
 f=0;h=0;pc=0
 do j=1,p%np
 if(p%procedures(j)%name=='writer')f=j
 if(p%procedures(j)%name=='peek')h=j
 enddo
 do j=1,p%nc
 if(p%code(j)%scope==h.and.p%code(j)%op==op_call)pc=j
 enddo
 call check(pc>0.and.f>0,'locate sibling call mutation')
 q=p;q%code(pc)%symbol=f;d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0.and.d%message=='ordinary function cannot modify an older host activation', &
 'runtime root relative frame guard rejects sibling write')
 d=diagnostic_t();call verify_frontend(source,q,d)
 call check(d%code/=0,'source binding rejects sibling call target replacement')
 print *,'PASS: host array write runtime checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'parse source')
 call verify_frontend(text,p,d);call check(d%code==0,'bind source')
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
