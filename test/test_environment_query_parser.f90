! SPDX-License-Identifier: MIT
program test_environment_query_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='character(12)::v'//nl//'integer::n,s'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,i
 call accepted('program p'//nl//'call get_environment_variable("PATH")'//nl//'end program')
 call check(p%code(p%entry_pc)%op==op_environment_query,'opcode')
 call check(size(p%code(p%entry_pc)%items)==5,'five slots')
 call check(all(p%code(p%entry_pc)%items(2:)==0),'omitted slots')
 call accepted('program p'//nl//decl//'call get_environment_variable("PATH",v,n,s,.false.)'//nl//'end program')
 call accepted('program p'//nl//decl// &
  'call get_environment_variable(status=s,name="PATH",trim_name=.true.,value=v,length=n)'//nl//'end program')
 call accepted('program p'//nl//decl//'call get_environment_variable(trim("PATH ")//"",v)'//nl//'end program')
 call accepted('program p'//nl//'character(0)::v'//nl//'call get_environment_variable("X",v)'//nl//'end program')
 call rejected('program p'//nl//'call get_environment_variable()'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable(value=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable(name="X",name="Y")'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable(name="X",v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable("X",bogus=v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable(1,v)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable("X",value=(v))'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable("X",length=1)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable("X",length=n,status=n)'//nl//'end program')
 call rejected('program p'//nl//decl//'call get_environment_variable("X",trim_name=1)'//nl//'end program')
 call rejected('program p'//nl//'integer(8)::n'//nl//'call get_environment_variable("X",length=n)'//nl//'end program')
 call rejected('program p'//nl//'character(1),parameter::v="a"'//nl// &
  'call get_environment_variable("X",value=v)'//nl//'end program')
 call rejected('program p'//nl//'integer::get_environment_variable'//nl// &
  'call get_environment_variable("X")'//nl//'end program')
 call accepted('program p'//nl//'call get_environment_variable(1)'//nl//'contains'//nl// &
  'subroutine get_environment_variable(x)'//nl//'integer,intent(in)::x'//nl//'end subroutine'//nl//'end program')
 do i=1,p%nc
  call check(p%code(i)%op/=op_environment_query,'user procedure priority')
 enddo
 call accepted('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(v,n,s,t)'//nl// &
  'character(10),optional,intent(out)::v'//nl//'integer,optional,intent(out)::n,s'//nl// &
  'logical,optional,intent(in)::t'//nl//'call get_environment_variable("X",v,n,s,t)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(v)'//nl// &
  'character(10),intent(in)::v'//nl//'call get_environment_variable("X",v)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
  'call get_environment_variable("X")'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'function unix() result(b)'//nl// &
  'logical::b'//nl//'character(100)::path'//nl//'call get_environment_variable("PATH",path)'//nl// &
  'b=path(1:1)=="/"'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'call get_environment_variable(f())'//nl//'contains'//nl// &
  'function f() result(v)'//nl//'character(1)::v'//nl//'v="X"'//nl//'end function'//nl//'end program')
 print *,checks,' environment query parser checks passed'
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
