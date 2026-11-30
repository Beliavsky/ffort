! SPDX-License-Identifier: MIT
program test_dynamic_output_unit_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k
 call accepted('program p'//nl//'write(6,*) 1'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_print.and.p%code(k)%a>0.and.p%code(k)%symbol==0,'literal unit descriptor')
 call accepted('program p'//nl//'integer::u'//nl//'write(u,*) 1'//nl//'end program')
 call check(p%code(p%entry_pc)%symbol>0,'bare unit symbol retained')
 call accepted('program p'//nl//'integer::u'//nl//'write((u),*) 1'//nl//'end program')
 call check(p%code(p%entry_pc)%symbol==0,'parenthesized unit is computed')
 call accepted('program p'//nl//'integer::u'//nl//'write(unit=u+1,fmt="(i0)") 1'//nl//'end program')
 call accepted('program p'//nl//'integer::s'//nl//'write(6+0,"(i0)",iostat=s) 1'//nl//'end program')
 call accepted('program p'//nl//'character(4)::f'//nl//'write(6,f)'//nl//'end program')
 call check(size(p%code(p%entry_pc)%items)==0.and.p%code(p%entry_pc)%format_expr>0,'dynamic format without items')
 call accepted('program p'//nl//'write(6,"(i0)",advance="no") 1'//nl//'end program')
 call accepted('program p'//nl//'write(f(),*) 1'//nl//'contains'//nl// &
  'function f() result(u)'//nl//'integer::u'//nl//'u=6'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'call w()'//nl//'contains'//nl//'subroutine w(outu)'//nl// &
  'integer,optional,intent(in)::outu'//nl//'write(default(6,outu),"(i0)") 1'//nl//'end subroutine'//nl// &
  'function default(a,b) result(u)'//nl//'integer,intent(in)::a'//nl// &
  'integer,optional,intent(in)::b'//nl//'integer::u'//nl//'u=a'//nl// &
  'if(present(b))u=b'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'character(10)::s'//nl//'write(s,"(i0)") 1'//nl//'end program')
 call check(p%code(p%entry_pc)%op==op_write_internal,'internal character route retained')
 call rejected('program p'//nl//'write(6.0,*) 1'//nl//'end program')
 call rejected('program p'//nl//'write(.true.,*) 1'//nl//'end program')
 call rejected('program p'//nl//'integer::u(1)'//nl//'write(u,*) 1'//nl//'end program')
 call rejected('program p'//nl//'integer,pointer::u'//nl//'write(u+1,*) 1'//nl//'end program')
 call rejected('program p'//nl//'integer::u'//nl//'read(6+0,*)u'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
  'write(6+0,*) 1'//nl//'end subroutine'//nl//'end program')
 print *,checks,' dynamic output unit parser checks passed'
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
