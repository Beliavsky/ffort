! SPDX-License-Identifier: MIT
program test_copy_reservation
use, intrinsic :: iso_fortran_env, only: int64
use fi_ir, only: program_t, diagnostic_t, ex_variable, ty_derived_base, ty_integer, max_component_live_bytes
use fi_parser, only: parse_subset
use fi_runtime, only: execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(*),parameter::prefix='module m'//nl//'type box'//nl// &
 'integer,allocatable::a(:)'//nl//'end type'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'type(box)::r'//nl
character(*),parameter::good=prefix//'allocate(r%a(1))'//nl//'r%a=1'//nl//'end program'//nl
type(program_t)::p
type(diagnostic_t)::d
integer(int64),target::ledger
integer::i

call parse(good)
ledger=4096_int64
call execute_program(p,d,component_ledger=ledger)
call require(d%code==0.and.ledger==4096_int64,'successful frame must release its own reserve')

call parse(prefix//'allocate(r%a(20000))'//nl//'end program'//nl)
ledger=4096_int64
call execute_program(p,d,component_ledger=ledger)
call require(d%code==2.and.ledger==4096_int64,'error after admission must release its own reserve')
call require(index(d%message,'65536')>0,'owner cap diagnostic')

call parse(good)
ledger=max_component_live_bytes-1_int64
call execute_program(p,d,component_ledger=ledger)
call require(d%code==2.and.ledger==max_component_live_bytes-1_int64,'failed entry cannot consume live reserve')
call require(index(d%message,'reservation')>0,'aggregate cap diagnostic')

call parse(prefix//'allocate(r%a(1))'//nl//'r%a=1'//nl//'if(r%a(1)/=1) error stop 3'//nl//'end program'//nl)
do i=1,p%ne
 if(p%expressions(i)%kind/=ex_variable.or.p%expressions(i)%typ<=ty_derived_base)cycle
 p%expressions(i)%scope=p%np+1
 exit
end do
call require(i<=p%ne,'record expression for metadata probe')
ledger=4096_int64
call execute_program(p,d,component_ledger=ledger)
call require(d%code==2.and.ledger==4096_int64,'bad expression scope rejected without reserve leak')
call parse(prefix//'allocate(r%a(1))'//nl//'r%a=1'//nl//'if(r%a(1)/=1) error stop 3'//nl//'end program'//nl)
do i=1,p%ne
 if(p%expressions(i)%kind/=ex_variable.or.p%expressions(i)%typ<=ty_derived_base)cycle
 p%expressions(i)%typ=ty_integer
 exit
end do
call require(i<=p%ne,'record expression for forged type probe')
ledger=4096_int64
call execute_program(p,d,component_ledger=ledger)
call require(d%code==2.and.ledger==4096_int64,'forged intrinsic record expression type rejected without reserve leak')
print '(a)', 'PASS reservation cleanup and raw expressions'

contains

subroutine parse(s)
character(*),intent(in)::s
d=diagnostic_t()
call parse_subset(s,p,d)
call require(d%code==0,'parse fixture')
end subroutine

subroutine require(ok,msg)
logical,intent(in)::ok
character(*),intent(in)::msg
if(ok)return
if(allocated(d%message))print '(a)',d%message
error stop msg
end subroutine

end program
