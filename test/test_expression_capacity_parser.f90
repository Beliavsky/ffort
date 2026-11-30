! SPDX-License-Identifier: MIT
program test_expression_capacity_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call check(max_expressions==131072,'bounded expression cap')
 call check(max_instructions==32768,'bounded instruction cap updated independently')
 call build_source(20001)
 call parse_subset(source,p,d)
 call check(d%code==0,'past former expression limit')
 call check(p%ne==20001,'past former limit count')
 call build_source(max_expressions)
 call parse_subset(source,p,d)
 call check(d%code==0,'exact expression capacity')
 call check(p%ne==max_expressions,'exact count')
 call check(p%nc<max_instructions,'instruction headroom')
 call check(p%ns==0,'no symbol pressure')
 call build_source(max_expressions+1)
 call parse_subset(source,p,d)
 call check(d%code/=0,'capacity plus one rejected')
 call check(allocated(d%message),'overflow diagnostic allocated')
 call check(index(d%message,'Expression limit exceeded')>0,'capacity diagnostic')
 call parse_subset('program p'//nl//'print *,1'//nl//'end program',p,d)
 call check(d%code==0.and.p%ne==1,'clean parse after overflow')
 print *,checks,' expression capacity parser checks passed'
contains
 subroutine build_source(n)
  integer,intent(in)::n
  integer::rest,odd
  character(*),parameter::full_line='print *,1'//repeat('+1',49)//nl
  ! Each full line has 50 scalar literals and 49 binary nodes, not
  ! 50 separate list items. This leaves ample lexical-token headroom.
  source='program p'//nl//repeat(full_line,n/99)
  rest=mod(n,99)
  if(rest/=0)then
   odd=rest
   if(mod(rest,2)==0)odd=rest-1
   source=source//'print *,1'//repeat('+1',(odd-1)/2)
   if(rest/=odd)source=source//',1'
   source=source//nl
  endif
  source=source//'end program'//nl
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label
  if(allocated(d%message))print *,d%message
  stop 1
 end subroutine
end program
