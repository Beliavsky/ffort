! SPDX-License-Identifier: MIT
program test_list_character_element_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,i,n(2)'//nl//'character(8)::a(2),b(2,2),c(2,2,2)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i)'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_read_external.and.p%code(k)%format_expr==0,'list external opcode')
 call check(.not.allocated(p%code(k)%format).and.size(p%code(k)%items)==1,'single item without format')
 call check(p%expressions(p%code(k)%items(1))%kind==ex_element,'element target')
 call accepted('program p'//nl//decl//'read(unit=u,fmt=*,iostat=st)b(i,1)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*)c(1,i,2)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i,st'//nl//'character(8),allocatable::a(:)'//nl// &
  'read(u,*,iostat=st)a(i)'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine reader(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'character(*),allocatable,intent(out)::a(:)'//nl//'integer::i,st'//nl// &
  'allocate(a(2))'//nl//'do i=1,2'//nl//'read(u,*,iostat=st)a(i)'//nl// &
  'end do'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)n(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(i),a(1)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u+0,*,iostat=st)a(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(st)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(1:2)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)(a(i))'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,st'//nl//'character(8),pointer::a(:)'//nl// &
  'read(u,*,iostat=st)a(i)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'character(8),intent(in)::a(:)'//nl//'read(u,*)a(1)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'character(8),intent(out)::a(:)'//nl//'read(u,*)a(1)'//nl// &
  'end subroutine'//nl//'end program')
 print *,checks,' list-directed CHARACTER element parser checks passed'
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
