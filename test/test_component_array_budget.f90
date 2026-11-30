! SPDX-License-Identifier: MIT
program test_component_array_budget
use fi_ir
use fi_parser,only:parse_subset
use fi_runtime,only:execute_program
implicit none
character(*),parameter::nl=new_line('a')
character(:),allocatable::src
character(12)::num
integer::n,j,checks
type(program_t)::p
type(value_t)::v,bad
type(diagnostic_t)::d
checks=0
src='module m'//nl//'type::box'//nl//'real(kind=8),allocatable::x(:,:)'//nl// &
 'character(4),allocatable::labels(:)'//nl//'integer::tag=0'//nl//'end type'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'type(box)::a'//nl//'end program'//nl
call parse(src)
v%tag=ty_derived_base+1
allocate(v%record)
allocate(v%record%components(3),v%record%component_defined(3))
v%record%component_defined=.true.
v%record%components(1)%tag=ty_real;v%record%components(1)%real_kind=8
v%record%components(2)%tag=ty_character
v%record%components(3)%tag=ty_integer
allocate(v%record%components(1)%array)
v%record%components(1)%array%rank=2
v%record%components(1)%array%lower=[1,1];v%record%components(1)%array%upper=[2,2]
allocate(v%record%components(1)%array%reals(4),v%record%components(1)%array%defined(4))
v%record%components(1)%array%reals=0;v%record%components(1)%array%defined=.false.
 do n=1,9
 bad=v
 select case(n)
 case(1);bad%record%components(1)%array%rank=1
 case(2);bad%record%components(1)%array%upper=[3,2]
 case(3);allocate(bad%record%components(1)%array%integers(4))
 case(4);bad%record%components(1)%array%character_len=3
 case(5);deallocate(bad%record%components(1)%array%defined)
 case(6);bad%record%components(1)%array%lower(1)=-huge(1_8)
 case(7);allocate(bad%record%components(3)%array)
 case(8);bad%record%components(1)%tag=ty_integer
 case(9)
 deallocate(bad%record%components(1)%array%reals,bad%record%components(1)%array%defined)
 allocate(bad%record%components(1)%array%reals(6000),bad%record%components(1)%array%defined(6000))
 bad%record%components(1)%array%reals=0;bad%record%components(1)%array%defined=.false.
 bad%record%components(1)%array%upper=[6000,1]
 end select
 d=diagnostic_t();call execute_program(p,d,argument_values=[bad])
 call require(d%code/=0,'forged inbound payload')
 end do
! A program-wide record-slot reservation rejects before any payload allocation.
src='module m'//nl//'type::box'//nl//'real,allocatable::x(:)'//nl//'end type'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl
 do j=1,130
 write(num,'(i0)')j
 src=src//'type(box)::a'//trim(num)//nl
 end do
src=src//'end program'//nl
call parse(src);call execute_program(p,d)
call require(d%code/=0,'global reservation')
call require(index(d%message,'reservation')>0,'global reservation diagnostic')
! A forged rank-zero component must never read the unused scalar payload.
src='module m'//nl//'type::box'//nl//'real,allocatable::x(:)'//nl//'end type'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'type(box)::a'//nl//'allocate(a%x(2))'//nl//'a%x=3.0'//nl// &
 'print *,a%x'//nl//'end program'//nl
call parse(src)
do j=1,p%ne
 if(p%expressions(j)%kind/=ex_component)cycle
 p%expressions(j)%rank=0;p%expressions(j)%extent=0;p%expressions(j)%dims=0
end do
call execute_program(p,d)
call require(d%code/=0,'array field downgraded to scalar payload')
! Descriptor overhead counts even for an allocated zero-size array.
src='module m'//nl//'type::box'//nl//'real,allocatable::x(:),y(:),z(:),w(:)'//nl// &
 'end type'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'type(box)::a'//nl// &
 'allocate(a%x(2000))'//nl//'allocate(a%y(2000))'//nl//'allocate(a%z(1291))'//nl// &
 'allocate(a%w(0))'//nl//'end program'//nl
call parse(src);call execute_program(p,d)
call require(d%code/=0,'zero-size descriptor overhead cap')
call require(index(d%message,'65536')>0,'zero-size descriptor cap diagnostic')
print *,'PASS: component array budget checks:',checks
contains
subroutine parse(s)
character(*),intent(in)::s
d=diagnostic_t();call parse_subset(s,p,d)
if(d%code/=0)then
print *,d%message;error stop 'component budget parse'
end if
end subroutine
subroutine require(ok,label)
logical,intent(in)::ok
character(*),intent(in)::label
if(.not.ok)then
 print *,n,label;error stop 'component budget test'
end if
checks=checks+1
end subroutine
end program
