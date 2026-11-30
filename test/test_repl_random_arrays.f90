program test_repl_random_arrays
use, intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime
implicit none
character(*),parameter::nl=new_line('a'),head='program p'//nl//'real :: a(-1:2), z(0), x'//nl
 type(program_t)::p,q,bad
 type(diagnostic_t)::d
 type(scalar_session_t)::s,t
 type(value_t),allocatable::v(:),w(:)
 logical,allocatable::defined(:),flags(:)
 integer(int64)::lo
 integer::checks=0,j,r,frontier
call parse(head//'call random_number(a)'//nl,p)
call execute_scalar_session(s,p,d);call check(d%code==0,'array harvest')
call inspect_session_array(s,1,v,defined,lo,d)
call check(all(defined).and.lo==-1.and.all(v%r>=0).and.all(v%r<1),'all defined bounded')
frontier=scalar_session_frontier(s)
call execute_scalar_session(s,p,d)
call inspect_session_array(s,1,w,flags,lo,d)
call check(all(v%r==w%r).and.frontier==scalar_session_frontier(s),'no replay')
r=p%code(1)%a
 do j=1,10
 bad=p
 select case(j)
 case(1);bad%expressions(r)%rank=0
 case(2);bad%expressions(r)%extent=5
 case(3);bad%expressions(r)%real_kind=8
 case(4);bad%expressions(r)%parenthesized=.true.
 case(5);bad%expressions(r)%symbol=2
 case(6);bad%code(1)%b=1
 case(7);bad%expressions(r)%left=1
 case(8);bad%symbols(1)%rank=2
 case(9);bad%code(1)%symbol=2
 case(10);bad%expressions(r)%typ=ty_integer
 end select
 d=diagnostic_t();call execute_scalar_session(s,bad,d)
 call check(d%code/=0.and..not.scalar_session_tainted(s),'bad metadata before effects')
 end do
call parse(head//'call random_number(a)'//nl//'call random_number(a)'//nl,q)
d=diagnostic_t();call execute_scalar_session(s,q,d)
call check(d%code==0,'second harvest')
call inspect_session_array(s,1,w,flags,lo,d);call check(any(v%r/=w%r),'new RNG samples')
call reset_scalar_session(s)
call parse(head//'a=7'//nl,p);call execute_scalar_session(s,p,d)
call parse(head//'a=7'//nl//'call random_number(a)'//nl,q)
d=diagnostic_t();call execute_scalar_session(s,q,d,max_steps=2_int64)
call check(d%code/=0.and.scalar_session_tainted(s),'mid harvest budget failure taints')
! Public inspection correctly refuses a tainted session; transaction storage and
! RNG are additionally checked by the independent batch/session audit.
call reset_scalar_session(s)
call parse(head//'call random_number(z)'//nl//'call random_number(a)'//nl,p)
call execute_scalar_session(s,p,d);call inspect_session_array(s,1,v,defined,lo,d)
call parse(head//'call random_number(a)'//nl,p)
call execute_scalar_session(t,p,d);call inspect_session_array(t,1,w,flags,lo,d)
call check(d%code==0.and.all(v%r==w%r),'empty harvest preserves RNG')
print *,checks,' REPL random array checks passed'
contains
subroutine parse(src,prog)
character(*),intent(in)::src
type(program_t),intent(out)::prog
d=diagnostic_t();call parse_subset(src//'end program p'//nl,prog,d)
call check(d%code==0,'parse')
end subroutine
subroutine check(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
checks=checks+1
if(.not.ok)then
 print *, 'FAIL ',label
 if(allocated(d%message))print *,d%message
 stop 1
end if
end subroutine
end program
