! SPDX-License-Identifier: MIT
program test_large_component_records
use fi_ir, only: program_t, diagnostic_t
use fi_parser, only: parse_subset
use fi_frontend, only: verify_frontend
use fi_runtime, only: execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(*),parameter::header='module m'//nl//'implicit none'//nl//'type box'//nl// &
 'integer,allocatable::a(:),b(:)'//nl//'end type'//nl
character(*),parameter::main='end module'//nl//'program p'//nl//'use m'//nl// &
 'implicit none'//nl//'type(box)::r,q'//nl
character(:),allocatable::source
integer::checks
checks=0
source=header//main//'allocate(r%a(6000))'//nl//'r%a=7'//nl// &
 'q=r'//nl//'if(q%a(6000)/=7) error stop 1'//nl//'end program'//nl
call run(source,0,.false.,'default 64 KiB rejects',2)
call run(source,1,.true.,'opt-in admits large copy',0)
call run(source,0,.false.,'omitted option does not inherit opt-in',2)
call run(source,1,.false.,'explicit false restores default',2)
! Exact integer storage accounting: descriptor 512 + elements * 12.
source=header//main//'allocate(r%a(24533))'//nl//'r%a=9'//nl// &
 'if(r%a(24533)/=9) error stop 1'//nl//'end program'//nl
call run(source,1,.true.,'last fitting 288 KiB integer count',0)
source=header//main//'allocate(r%a(24534))'//nl//'end program'//nl
call run(source,1,.true.,'first over 288 KiB integer count',2)
source=header//main//'allocate(r%a(12245),r%b(12245))'//nl//'r%a=2'//nl// &
 'r%b=3'//nl//'end program'//nl
call run(source,1,.true.,'group total fits cap',0)
source=header//main//'allocate(r%a(12245),r%b(12246))'//nl//'end program'//nl
call run(source,1,.true.,'group sum exceeds cap',2)
source=header//'contains'//nl//'function make() result(x)'//nl//'type(box)::x'//nl// &
 'allocate(x%a(6000))'//nl//'x%a=11'//nl//'end function'//nl// &
 'subroutine change(x)'//nl//'type(box),intent(inout)::x'//nl// &
 'x%a(6000)=12'//nl//'end subroutine'//nl//main// &
 'r=make()'//nl//'call change(r)'//nl//'if(r%a(6000)/=12) error stop 1'//nl//'end program'//nl
call run(source,1,.true.,'option propagates through function and subroutine',0)
call run(source,0,.false.,'later recursive call keeps default',2)
print *, 'PASS: large component record native checks',checks
contains
subroutine run(src,present_option,enabled,label,want)
character(*),intent(in)::src,label
integer,intent(in)::present_option,want
logical,intent(in)::enabled
type(program_t)::p
type(diagnostic_t)::d
call parse_subset(src,p,d)
call require(d%code==0,label//' parse',d)
call verify_frontend(src,p,d)
call require(d%code==0,label//' frontend',d)
if(present_option==1)then
 call execute_program(p,d,large_component_records=enabled)
else
 call execute_program(p,d)
end if
call require(d%code==want,label,d)
if(want/=0)then
 call require(allocated(d%message),label//' diagnostic present',d)
 call require(index(d%message,'record')>0.or.index(d%message,'payload')>0,label//' bounded diagnostic',d)
end if
checks=checks+1
end subroutine
subroutine require(ok,label,d)
logical,intent(in)::ok
character(*),intent(in)::label
type(diagnostic_t),intent(in)::d
if(ok)return
print *,label,d%code
if(allocated(d%message))print *,d%message
error stop 1
end subroutine
end program
