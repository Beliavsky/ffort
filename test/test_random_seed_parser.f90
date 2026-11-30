! SPDX-License-Identifier: MIT
program test_random_seed_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::n,v(2)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,i
 call accepted('program p'//nl//'call random_seed'//nl//'end program')
 call check(.not.allocated(p%code(p%entry_pc)%items),'legacy empty representation')
 call accepted('program p'//nl//'call random_seed()'//nl//'end program')
 call check(.not.allocated(p%code(p%entry_pc)%items),'parenthesized empty representation')
 call accepted('program p'//nl//decl//'call random_seed(size=n)'//nl//'end program')
 call check(size(p%code(p%entry_pc)%items)==3,'three control slots')
 call accepted('program p'//nl//decl//'call random_seed(n)'//nl//'end program')
 call accepted('program p'//nl//decl//'call random_seed(put=v+1)'//nl//'end program')
 call accepted('program p'//nl//decl//'call random_seed(get=v)'//nl//'end program')
 call accepted('program p'//nl//'integer,allocatable::v(:)'//nl//'call random_seed(get=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(size=n,size=n)'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(size=n,v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(bad=n)'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(size=n,get=v)'//nl//'end program')
 call rejected('program p'//nl//'integer(8)::n'//nl//'call random_seed(size=n)'//nl//'end program')
 call rejected('program p'//nl//'integer(8)::v(1)'//nl//'call random_seed(put=v)'//nl//'end program')
 call rejected('program p'//nl//'integer::v(1,1)'//nl//'call random_seed(get=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(get=(v))'//nl//'end program')
 call rejected('program p'//nl//decl//'call random_seed(size=1)'//nl//'end program')
 call rejected('program p'//nl//'integer,parameter::v(1)=[1]'//nl//'call random_seed(get=v)'//nl//'end program')
 call rejected('program p'//nl//'call random_seed(put=f())'//nl//'contains'//nl// &
  'function f() result(v)'//nl//'integer::v(1)'//nl//'v=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'integer::random_seed'//nl//'call random_seed()'//nl//'end program')
 call accepted('program p'//nl//'call random_seed(1)'//nl//'contains'//nl// &
  'subroutine random_seed(x)'//nl//'integer,intent(in)::x'//nl//'end subroutine'//nl//'end program')
 do i=1,p%nc
  call check(p%code(i)%op/=op_random_seed,'user procedure priority')
 enddo
 call accepted('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(n,a,b)'//nl// &
  'integer,optional,intent(out)::n,b(:)'//nl//'integer,optional,intent(in)::a(:)'//nl// &
  'call random_seed(size=n,put=a,get=b)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(n)'//nl// &
  'integer,intent(in)::n'//nl//'call random_seed(size=n)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
  'call random_seed()'//nl//'end subroutine'//nl//'end program')
 print *,checks,' RANDOM_SEED parser checks passed'
contains
 subroutine accepted(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code==0,'accepted source')
 end subroutine
 subroutine rejected(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code/=0,'rejected source')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,' check ',checks
  if(allocated(diag%message))print *,diag%message
  stop 1
 end subroutine
end program
