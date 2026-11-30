! SPDX-License-Identifier: MIT
program test_instruction_capacity_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,k,pc
 source='program p'//nl//'integer::x'//nl//'x=0'//nl//repeat('continue'//nl,8100)// &
 'if(x==0)then'//nl//'x=7'//nl//'else'//nl//'x=9'//nl//'end if'//nl// &
 'if(x/=7)error stop 1'//nl//'end program'
 call parse_subset(source,p,d);call check(d%code==0.and.p%nc>8000,'high instruction parse')
 call verify_frontend(source,p,d);call check(d%code==0,'high instruction trusted binding')
 call execute_program(p,d);call check(d%code==0,'high branch targets execute')
 pc=p%nc-1
 do k=1,12
 bad=p
 select case(k)
 case(1);bad%nc=-1
 case(2);bad%nc=max_instructions+1
 case(3);deallocate(bad%code)
 case(4);deallocate(bad%code);allocate(bad%code(p%nc-1))
 case(5);deallocate(bad%code);allocate(bad%code(max_instructions+1))
 case(6)
 deallocate(bad%code);allocate(bad%code(0:max_instructions-1));bad%code(0:p%nc-1)=p%code(:p%nc)
 case(7);bad%code(8102)%target=max_instructions+2
 case(8);bad%code(8102)%target=1
 case(9);bad%code(8103)%line=bad%code(8104)%line
 case(10);bad%code(8101)%a=1
 case(11);bad%code(8102)%target=8102
 case(12);bad%code(8104)%target=8104
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d);call check(d%code/=0,'hostile instruction metadata rejected')
 if(k==8.or.k==11.or.k==12)then
 call check(allocated(d%message),'forward-target diagnostic allocated')
 call check(d%message=='FortFront adapter: forward control target is not forward','precise forward-target diagnostic')
 endif
 enddo
 bad=p;deallocate(bad%code);allocate(bad%code(p%nc));bad%code=p%code(:p%nc)
 d=diagnostic_t();call verify_frontend(source,bad,d);call check(d%code==0,'compact physical code storage admitted')
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy retry')
 source='program p'//nl//repeat('continue'//nl,max_instructions)//'end program'
 call parse_subset(source,p,d);call check(d%code==0.and.p%nc==max_instructions,'exact-cap source parse')
 call verify_frontend(source,p,d);call check(d%code==0,'exact-cap source binding')
 call execute_program(p,d);call check(d%code==0,'exact-cap execution')
 print *,'PASS: instruction capacity frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label,' mutation',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
